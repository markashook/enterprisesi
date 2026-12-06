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
The DCO records the signer's certification of their right to contribute. Any
contractual indemnity would require a separate agreement.

## Signing off commits

Every non-merge commit in a pull request needs a human DCO sign-off. If you are
the human author, use the name and email address in the commit's author metadata:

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

If the DCO check fails, you can amend the affected commits and force-push your
branch:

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
commit in a pull request using its author metadata and message trailers.

- **Human-authored commits** shall contain a `Signed-off-by` line that matches the
  commit author's name and email.
- **Agent-authored commits** shall contain a `Signed-off-by` line that matches its
  identity and the human responsible for its contributions shall certify them and 
  be listed in the [CONTRIBUTORS.md](CONTRIBUTORS.md).

## AI-assisted contributions

AI agents are welcome for code, tests, and documentation. A human must review
the changes before submission, verify them with the applicable checks, and take
responsibility for the contribution and its licensing.

- Include the model when known in the pull request description.
- In the pull request description, name the agent, briefly describe what it
  did, and give the name and GitHub handle of the human who asked it to do the
  work. If different people directed different parts, say who directed each
  part. Include this disclosure even if the requester is also the author,
  submitter, or DCO signer.

### Example pull request disclosure

```text
AI assistance: GitHub Copilot drafted the documentation changes.
Requested by: Jane Contributor (@jane-contributor)
```

### Example commit message trailers

```text
Co-authored-by: copilot-swe-agent[bot] <198982749+Copilot@users.noreply.github.com>
Signed-off-by: Jane Contributor <jane@example.com>
```

Maintainers check these disclosures during pull request review. The DCO job
checks commit sign-offs.

### AI agents as commit authors

AI agents such as Copilot may be listed as commit authors. When crediting an
agent in [CONTRIBUTORS.md](CONTRIBUTORS.md), use the type `AI agent` and fill in
**Directed by** with the name and GitHub handle of the human who requested the
work. The `AGENT_GITHUB_IDS` list in the `dco` job of
[ci.yml](.github/workflows/ci.yml) identifies recognized agents by account ID in
their GitHub `ID+USERNAME@users.noreply.github.com` commit addresses. A username
change on the same account still matches. A new agent account or a different
commit address format requires updating the CI configuration. See
[GitHub's email address reference](https://docs.github.com/en/account-and-profile/reference/email-addresses-reference#your-noreply-email-address).

GitHub Copilot cloud agent can credit the requester as a co-author when it is
the commit author. Include the human requester's identity in the PR disclosure
and have a human certify the reviewed commits. When GitHub asks for workflow
approval, a maintainer with write access reviews the changes and selects
**Approve and run workflows**. See [Copilot commit attribution](https://docs.github.com/en/copilot/how-tos/copilot-on-github/use-copilot-agents/manage-and-track-agents#trace-commits-to-session-logs)
and [workflow approval](https://docs.github.com/en/copilot/how-tos/use-copilot-agents/cloud-agent/troubleshoot-cloud-agent#my-github-actions-workflows-are-not-running-when-copilot-pushes).

## Licensing of contributions

Unless you explicitly state otherwise, any contribution you submit is licensed
under the MIT License in [LICENSE](LICENSE), with the same terms as the rest of
the project. You keep your copyright; the sign-off certifies your right to make the
contribution under that license.

## Before you submit

- Keep changes focused and avoid unrelated edits.
- Run the checks in [AGENTS.md](AGENTS.md#verification) that apply to your change.
- Update the documentation that describes the behavior you changed.
- Include the [AI assistance disclosure](#ai-assisted-contributions) if an AI
  agent contributed to the changes.
- Do not commit secrets, credentials, `.env` files, runtime data, or vendored
  binaries. See [.gitignore](.gitignore).
- Report security vulnerabilities privately as described in
  [SECURITY.md](SECURITY.md), not in public issues or pull requests.

## Credit

Contributors are listed in [CONTRIBUTORS.md](CONTRIBUTORS.md). Add yourself in
your pull request when you make your first contribution.
