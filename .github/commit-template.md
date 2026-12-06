# GitHub Copilot agent commit template

Before committing, ensure your agent identity details are in the repository's [contributors file](/CONTRIBUTORS.md), adding them if missing and following its existing format. Use accurate identity details; do not invent a name or email address. You may reference the identity of the human user account under which you are being commanded to act in the commit message, but the Signed-off-by entry must be present in the contributors file.

Write the commit message using this format, replacing the placeholders with the actual change and your configured Git author identity:

```text
<concise summary of the change>

<optional explanation of the change>

Signed-off-by: <author name> <author email>
```

The sign-off must be a Git trailer on its own line, separated from the message body by a blank line. Use `git commit -s` to add it from the configured author identity. Only sign off if the contribution satisfies the repository's applicable sign-off requirements.
