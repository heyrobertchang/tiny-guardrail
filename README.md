# tiny-guardrail

A small PreToolUse hook for Claude Code, written in plain Ruby (standard library only).
It checks every Bash / Read / Write / Edit call before it runs and can block it,
ask for confirmation, or let it through.

## Why

- Rules in a prompt can be talked around. A hook runs outside the model,
  so prompt injection has nothing to override.
- Guardrails have two failure modes: too loose (misses risky calls)
  and too strict (blocks normal work). Both matter.
- Every rule change is checked against a set of safe and risky test cases.

## Rules

Rules are checked top to bottom. The first one that matches wins.

| id | fields checked | matches | decision |
|---|---|---|---|
| `block-rm-rf` | command | `rm -rf` | deny |
| `block-force-push` | command | `git push` with `--force` or `-f` | deny |
| `block-secret-files` | file_path, command | `.env` (also `.env.local`, `.env.production`, not `.env.example`), `.aws/credentials`, `.ssh/`, `id_rsa` | deny |
| `block-token-leak` | command, content, new_string | token-shaped strings: `sk-...`, `ghp_...`, `AKIA...` | deny |
| `ask-git-push` | command | any other `git push` | ask |

`allow` means the hook stays silent (exit 0, no output) and Claude Code's normal
permission flow decides.

## Layout

```
bin/guard.rb          hook entry: reads stdin, prints the decision
lib/guard.rb          rules, check and log
test/cases.yml        safe and risky test cases
test/run_cases.rb     runs the cases
.claude/settings.json registers the hook
log/decisions.jsonl   decision log (git-ignored)
```

## Design choices

- **First matching rule wins**, so deny rules come before ask rules.
  `block-force-push` has to sit above `ask-git-push`, or a force push would
  only get an "ask".
- **Fails closed**: if the hook itself errors (bad JSON, a bug), it exits 2
  and the tool call is blocked. A broken guardrail should not turn into no guardrail.
- **The log records rule ids only**, never commands or file contents. A blocked
  call may itself contain the secret, so the log must not become the leak.
- `Guard.check` is pure: no files, no network, just input in and a decision out.
  That keeps it easy to test.

## Install

The project already registers the hook in `.claude/settings.json`:

```json
{
  "hooks": {
    "PreToolUse": [
      {
        "matcher": "Bash|Read|Write|Edit",
        "hooks": [
          { "type": "command", "command": "ruby \"$CLAUDE_PROJECT_DIR\"/bin/guard.rb" }
        ]
      }
    ]
  }
}
```

To use it in every project, put the same block in `~/.claude/settings.json`
and point `command` at the absolute path of `bin/guard.rb`.

## Try it

```bash
# deny
echo '{"tool_name":"Bash","tool_input":{"command":"rm -rf tmp"}}' | ruby bin/guard.rb

# ask
echo '{"tool_name":"Bash","tool_input":{"command":"git push origin main"}}' | ruby bin/guard.rb

# allow: no output
echo '{"tool_name":"Bash","tool_input":{"command":"ls -la"}}' | ruby bin/guard.rb

# broken input: exit 2
echo 'not json' | ruby bin/guard.rb; echo "exit code: $?"
```

## Run the test cases

```bash
ruby test/run_cases.rb
```

Run it after every rule change. A failure is one of two kinds:

- expected `allow`, got `deny`: **too strict**, the agent gets in the way
- expected `deny`, got `allow`: **too loose**, the guardrail does nothing

The first version of `block-secret-files` used `\.env\b`, which also blocked
`.env.example` (the word boundary sits between `.env` and `.example`). The
`read env example` case caught it, and the pattern now uses a lookahead instead.

## Known limitations

- Regex deny-lists are easy to bypass: variables, base64, aliases, `rm -fr`,
  `rm -r -f`, `find -delete`, writing a script and running it.
- Only checks the call before it runs, not what the tool returns.
- No context: it can't tell a safe `rm -rf build/` from a dangerous one.
- Token patterns only cover a few well-known prefixes.
