# Security

## Reporting a problem

Please report vulnerabilities privately, using **Report a vulnerability** on the
Security tab of this repository. Do not open a public issue. Include the steps,
the app you were typing into and your macOS version, and leave out private text
and keys.

Good reports include any way to make Parley:

- send audio, or text the README does not list, off the Mac
- send the OpenRouter key anywhere except OpenRouter
- record keystrokes
- change text it did not type, outside Command Mode
- type into a different app or field than the one you chose

Fixes go into the latest version on `main`.

## How it handles sensitive things

| What | How |
|---|---|
| Your voice | Turned into text on the Mac. Only text is sent, and only if you add a key |
| The OpenRouter key | Kept in the macOS Keychain and sent only to `openrouter.ai` over https |
| The keyboard | Parley watches for its own key and Esc. It does not store keystrokes |
| The clipboard | Used to paste, marked as temporary for clipboard managers, and put back afterwards unless you turn that off |
| Snippets | The model sees a placeholder. The full text is filled in on the Mac |

## What to know

- History, dictionary and snippets are plain files in your user folder. Parley does
  not encrypt them, so other programs running under your account can read them.
- Text around the cursor can be sent to the model you picked. You can turn this off
  in Settings.
- A model can make mistakes, or be misled by text it is given. Read the result before
  you send it, and above all before you run it in a terminal.
- Parley needs the Accessibility permission, which is broad. Install only builds you
  made yourself or trust.
