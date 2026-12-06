# GitHub Copilot agent commit template

Before committing, add the agent's name to the [contributors file](../CONTRIBUTORS.md) if needed and verify that the human signer is listed there. Human contributors can use their name with a public email address or GitHub profile link. Use the signer's actual Git identity in the commit trailer.

Write the commit message using this format, replacing the placeholders with the actual change and your configured Git author identity:

```text
<concise summary of the change>

<optional explanation of the change>

Signed-off-by: <author name> <author email>
```

The sign-off must be a Git trailer on its own line, separated from the message body by a blank line. Use `git commit -s` to add it from the configured author identity. Only sign off if the contribution satisfies the repository's applicable sign-off requirements.
