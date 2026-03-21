require "json"
require "time"

module Guard
  RULES = [
    {
      id: "block-rm-rf",
      fields: ["command"],
      pattern: /\brm\s+-rf\b/,
      action: "deny",
      reason: "Recursive force delete is blocked."
    },
    {
      id: "block-force-push",
      fields: ["command"],
      pattern: /\bgit\s+push\b.*(--force|\s-f\b)/,
      action: "deny",
      reason: "Force push is blocked."
    },
    {
      id: "block-secret-files",
      fields: ["file_path", "command"],
      # `\.env\b` also matched `.env.example` (the `\b` sits between `.env`
      # and `.example`), which blocked a file agents need to read. Now `.env`
      # must not be followed by a word char or a dot, except the real secret
      # variants `.env.local` and `.env.production`.
      pattern: /(\.env(\.local|\.production)?(?![\w.])|\.aws\/credentials|\.ssh\/|id_rsa)/,
      action: "deny",
      reason: "Access to secret files is blocked."
    },
    {
      id: "block-token-leak",
      fields: ["command", "content", "new_string"],
      pattern: /(sk-[A-Za-z0-9_-]{20,}|ghp_[A-Za-z0-9]{30,}|AKIA[0-9A-Z]{16})/,
      action: "deny",
      reason: "This looks like it contains a secret token."
    },
    {
      id: "ask-git-push",
      fields: ["command"],
      pattern: /\bgit\s+push\b/,
      action: "ask",
      reason: "Pushing to a remote needs a human to confirm."
    }
  ]

  LOG_PATH = File.expand_path("../log/decisions.jsonl", __dir__)

  # First matching rule wins, so deny rules must stay above ask rules.
  def self.check(input)
    tool_input = input["tool_input"] || {}

    RULES.each do |rule|
      rule[:fields].each do |field|
        value = tool_input[field]
        next unless value.is_a?(String)

        if value.match?(rule[:pattern])
          return { action: rule[:action], rule_id: rule[:id], reason: rule[:reason] }
        end
      end
    end

    { action: "allow", rule_id: nil, reason: nil }
  end

  # Only the tool name, action and rule id are logged. Never the command or
  # file content: a blocked call may itself contain the secret.
  def self.log(input, decision)
    entry = {
      time: Time.now.utc.iso8601,
      tool: input["tool_name"],
      action: decision[:action],
      rule_id: decision[:rule_id]
    }
    File.open(LOG_PATH, "a") do |file|
      file.puts(JSON.generate(entry))
    end
  end
end
