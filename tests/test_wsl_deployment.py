"""Render Compose and exercise provisioning/migration without starting containers."""
import json
import os
from pathlib import Path
import shlex
import shutil
import subprocess
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[1]
DEPLOYMENT = ROOT / "deployments" / "wsl2"
BASH = r"C:\Program Files\Git\bin\bash.exe" if os.name == "nt" else shutil.which("bash")


def shell_path(path):
    value = str(path).replace("\\", "/")
    if os.name == "nt":
        return "/" + value[0].lower() + value[2:]
    return value


class ComposeTests(unittest.TestCase):
    def render(self, podman=False, secrets=True):
        provider = shutil.which("docker-compose")
        command = [provider] if provider else ["docker", "compose"]
        command += ["--env-file", str(DEPLOYMENT / "enterprisesi-wsl2.env.example"),
                    "-f", str(DEPLOYMENT / "docker-compose.yml")]
        if podman:
            command += ["-f", str(DEPLOYMENT / "docker-compose.podman.yml")]
        env = os.environ.copy()
        env["LITELLM_MASTER_KEY"] = "sk-validation-only" if secrets else ""
        env["LITELLM_DATABASE_PASSWORD"] = "validation-password-only" if secrets else ""
        return subprocess.run(command + ["config", "--format", "json"], env=env,
                              capture_output=True, text=True, timeout=30)

    def test_docker_readiness_gpu_storage_and_limits(self):
        result = self.render()
        self.assertEqual(result.returncode, 0, result.stderr)
        config = json.loads(result.stdout)
        services = config["services"]
        self.assertTrue(config["networks"]["model-net"]["internal"])
        for name, service in services.items():
            self.assertRegex(service["image"], r"@sha256:[a-f0-9]{64}$")
            self.assertNotIn("container_name", service)
            self.assertGreater(int(service["mem_limit"]), 0)
            self.assertGreater(float(service["cpus"]), 0)
            self.assertEqual(service["logging"]["options"]["max-size"], "10m")
            for volume in service["volumes"] if "volumes" in service else []:
                if volume["type"] == "bind":
                    self.assertTrue(volume["read_only"])
            if name != "model-init":
                self.assertIn("healthcheck", service)
        gpu = services["ollama"]["deploy"]["resources"]["reservations"]["devices"]
        self.assertEqual(gpu[0]["driver"], "nvidia")
        self.assertEqual(gpu[0]["capabilities"], ["gpu"])
        self.assertNotIn("ports", services["ollama"])
        self.assertEqual(set(services["ollama"]["networks"]), {"model-net"})
        self.assertEqual(set(services["model-init"]["networks"]), {"provisioning-net"})
        for name in ("ollama", "litellm"):
            self.assertEqual(services[name]["depends_on"]["model-init"]["condition"],
                             "service_completed_successfully")
        self.assertEqual(services["litellm"]["depends_on"]["litellm-db"]["condition"],
                         "service_healthy")
        webui = services["open-webui"]
        self.assertEqual(webui["environment"]["ENABLE_OPENAI_API"], "true")
        self.assertEqual(webui["environment"]["OPENAI_API_BASE_URL"], "http://litellm:4000/v1")
        for name in ("litellm", "open-webui"):
            self.assertTrue(all(port["host_ip"] == "127.0.0.1" for port in services[name]["ports"]))
        redis = services["litellm-redis"]
        self.assertNotIn("volumes", redis)
        self.assertEqual(redis["command"][redis["command"].index("--appendonly") + 1], "no")
        self.assertEqual(redis["command"][redis["command"].index("--save") + 1], "")

    def test_podman_resets_docker_gpu_reservation(self):
        result = self.render(podman=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        ollama = json.loads(result.stdout)["services"]["ollama"]
        reservation = ollama.get("deploy", {}).get("resources", {}).get("reservations", {})
        self.assertFalse(reservation.get("devices"))
        self.assertEqual(ollama["devices"][0]["source"], "nvidia.com/gpu=all")

    def test_missing_credentials_fail_rendering(self):
        result = self.render(secrets=False)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("LITELLM_", result.stderr)


class ShellTests(unittest.TestCase):
    def setUp(self):
        self.directory = tempfile.TemporaryDirectory(prefix="enterprisesi-tests-")
        self.addCleanup(self.directory.cleanup)
        self.root = Path(self.directory.name)
        self.env = os.environ.copy()

    def run_script(self, source, replacements, arguments=()):
        text = (DEPLOYMENT / source).read_text()
        for old, new in replacements.items():
            text = text.replace(old, shlex.quote(shell_path(new)) + ("/" if old.endswith("/") else ""))
        script = self.root / source
        script.write_text(text, newline="\n")
        self.env["TEST_SCRIPT"] = shell_path(script)
        self.env["TEST_BIN"] = shell_path(self.root)
        return subprocess.run([BASH, "-c",
                               'export PATH="$TEST_BIN:$PATH"; exec bash "$TEST_SCRIPT" "$@"',
                               "test", *arguments], env=self.env, capture_output=True,
                              text=True, timeout=15)

    def provision(self, models, fail=False, offline="false"):
        mock = self.root / "ollama"
        mock.write_text(
            '#!/bin/bash\nset -eu\n'
            'case "$1" in\n'
            'serve) trap "exit 0" TERM; while :; do sleep 0.1; done ;;\n'
            'list) exit 0 ;;\n'
            'show) grep -Fxq "$2" "$TEST_MODELS" ;;\n'
            'pull) if [ "$TEST_FAIL_PULL" = 1 ]; then echo "pull failed" >&2; exit 9; fi; '
            'printf "%s\\n" "$2" >> "$TEST_MODELS" ;;\n'
            '*) exit 2 ;;\nesac\n', newline="\n")
        mock.chmod(0o755)
        available = self.root / "available"
        if not available.exists():
            available.write_text("")
        self.env.update(OLLAMA_MODELS_TO_PULL=models, ENTERPRISEAI_OFFLINE=offline,
                        TEST_FAIL_PULL="1" if fail else "0",
                        TEST_MODELS=shell_path(available))
        config = self.root / "config"
        config.mkdir(exist_ok=True)
        return self.run_script("provision-models.sh",
                               {"/config/": config,
                                "/opt/enterprisesi/settings.yaml":
                                    DEPLOYMENT / "data" / "litellm" / "config.yaml.txt"})

    def test_provision_generates_exact_aliases_and_reuses_models(self):
        result = self.provision("example:1|team/model:2")
        self.assertEqual(result.returncode, 0, result.stderr)
        config = (self.root / "config" / "config.yaml").read_text()
        expected = (
            "model_list:\n"
            "  - model_name: local/example:1\n    litellm_params:\n"
            "      model: ollama_chat/example:1\n      api_base: http://ollama:11434\n"
            "  - model_name: local/team/model:2\n    litellm_params:\n"
            "      model: ollama_chat/team/model:2\n      api_base: http://ollama:11434\n")
        settings = (DEPLOYMENT / "data" / "litellm" / "config.yaml.txt").read_text()
        self.assertEqual(config, expected + settings)
        result = self.provision("example:1|team/model:2", fail=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual((self.root / "available").read_text().splitlines(),
                         ["example:1", "team/model:2"])

    def test_invalid_model_names_fail_before_provisioning(self):
        for models in ("|example", "example|", "example||other", "example:1\ninjected", "bad name",
                       "example:1|example:1"):
            result = self.provision(models)
            self.assertNotEqual(result.returncode, 0, models)
            self.assertRegex(result.stderr, r"Invalid Ollama model|Model names must not be empty")
            self.assertFalse((self.root / "config" / "config.yaml").exists())

    def test_offline_provisioning_reuses_models_but_never_pulls_missing_ones(self):
        (self.root / "available").write_text("present:1\n")
        result = self.provision("present:1", fail=True, offline="true")
        self.assertEqual(result.returncode, 0, result.stderr)
        config = self.root / "config" / "config.yaml"
        previous = config.read_text()
        result = self.provision("present:1|missing:1", fail=True, offline="true")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("offline provisioning cannot pull", result.stderr)
        self.assertNotIn("pull failed", result.stderr)
        self.assertEqual(config.read_text(), previous)
        self.assertEqual((self.root / "available").read_text(), "present:1\n")

    def test_offline_mode_rejects_invalid_values(self):
        result = self.provision("example:1", offline="yes")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("ENTERPRISEAI_OFFLINE must be true or false", result.stderr)
        self.assertFalse((self.root / "config" / "config.yaml").exists())

    def test_failed_pull_preserves_previous_config(self):
        config = self.root / "config"
        config.mkdir()
        (config / "config.yaml").write_text("previous configuration")
        result = self.provision("missing:1", fail=True)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("pull failed", result.stderr)
        self.assertEqual((config / "config.yaml").read_text(), "previous configuration")

    def test_migration_copies_hidden_files_preserves_source_and_is_retryable(self):
        source, target = self.root / "source", self.root / "target"
        source.mkdir()
        target.mkdir()
        (source / ".hidden").write_text("keep")
        replacements = {"/source": source, "/target": target}
        for _ in range(2):
            result = self.run_script("migrate-data.sh", replacements, ("original-source",))
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual((source / ".hidden").read_text(), "keep")
            self.assertEqual((target / ".hidden").read_text(), "keep")
        result = self.run_script("migrate-data.sh", replacements, ("different-source",))
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("refusing to overwrite", result.stderr)

    def test_migration_refuses_unmarked_nonempty_destination(self):
        source, target = self.root / "source", self.root / "target"
        source.mkdir()
        target.mkdir()
        (target / "existing").write_text("original")
        result = self.run_script("migrate-data.sh", {"/source": source, "/target": target}, ("source",))
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual((target / "existing").read_text(), "original")


if __name__ == "__main__":
    unittest.main()
