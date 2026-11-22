# Contributing to EnterpriseSI

Thank you for your interest in contributing. This project accepts contributions
under the [MIT License](LICENSE) and requires every contribution to be signed off
under the [Developer Certificate of Origin](https://developercertificate.org/)
(DCO) version 1.1.

## Developer Certificate of Origin

By adding a `Signed-off-by` line to a commit, you certify that you have the right
to submit it under the MIT License, as described by the DCO:

> Developer Certificate of Origin
> Version 1.1
>
> By making a contribution to this project, I certify that:
>
> (a) The contribution was created in whole or in part by me and I have the right
> to submit it under the open source license indicated in the file; or
>
> (b) The contribution is based upon previous work that, to the best of my
> knowledge, is covered under an appropriate open source license and I have the
> right under that license to submit that work with modifications, whether created
> in whole or in part by me, under the same open source license (unless I am
> permitted to submit under a different license), as indicated in the file; or
>
> (c) The contribution was provided directly to me by some other person who
> certified (a), (b) or (c) and I have not modified it.
>
> (d) I understand and agree that this project and the contribution are public and
> that a record of the contribution (including all personal information I submit
> with it, including my sign-off) is maintained indefinitely and may be
> redistributed consistent with this project or the open source license(s)
> involved.

The full text is published at <https://developercertificate.org/>.

## Signing off commits

Every commit in a pull request must contain a sign-off line that matches the
commit author's name and email address exactly:

```text
Signed-off-by: Your Name <you@example.com>
```

Git adds this line automatically when you pass `-s` (or `--signoff`):

```powershell
git commit -s -m "Describe the change"
```

To configure Git to use your real name and email:

```powershell
git config user.name "Your Name"
git config user.email "you@example.com"
```

### Fixing a missing sign-off

If the DCO check fails, amend the affected commits and force-push your branch:

```powershell
# Latest commit only
git commit --amend -s --no-edit

# All commits on your branch (replace main with the target branch)
git rebase main --signoff
git push --force-with-lease
```

Only force-push branches that belong to you.

## Enforcement

The `DCO sign-off` job in
[.github/workflows/ci.yml](.github/workflows/ci.yml) checks every non-merge
commit in a pull request. A pull request cannot pass CI until each commit meets
one of these rules:

- **Human-authored commits** contain a `Signed-off-by` line that matches the
  commit author's name and email.
- **AI agent-authored commits** contain a `Signed-off-by` line from a human.
  Agents cannot certify the DCO, so a human who directs or reviews the work signs
  off on their behalf. The agent's own sign-off does not count.

Commits that lack a valid sign-off must be amended as described above.

### AI agents as authors

AI agents such as Copilot may be listed as commit authors and in
[CONTRIBUTORS.md](CONTRIBUTORS.md) with the type `AI agent`. The agent's author
email is listed in `AGENT_EMAILS` in the `dco` job of
[ci.yml](.github/workflows/ci.yml). When you add an agent, add its author email
there too, or its commits will be checked as human-authored.

## Licensing of contributions

Unless you explicitly state otherwise, any contribution you submit is licensed
under the MIT License in [LICENSE](LICENSE), with the same terms as the rest of
the project. You keep your copyright; the sign-off certifies your right to make the
contribution under that license.

## Before you submit

- Keep changes focused and avoid unrelated edits.
- Run the validation steps in
  [.agents/validation.md](.agents/validation.md) that apply to your change.
- Update the documentation that describes the behavior you changed.
- Do not commit secrets, credentials, `.env` files, runtime data, or vendored
  binaries. See [.gitignore](.gitignore).
- Report security vulnerabilities privately as described in
  [SECURITY.md](SECURITY.md), not in public issues or pull requests.

## Credit

Contributors are listed in [CONTRIBUTORS.md](CONTRIBUTORS.md). Add yourself in
your pull request when you make your first contribution.
