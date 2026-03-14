#!/usr/bin/env ruby
require "json"
require_relative "../lib/guard"

begin
  input = JSON.parse($stdin.read)
  decision = Guard.check(input)
  Guard.log(input, decision)

  if decision[:action] == "allow"
    exit 0
  end

  output = {
    "hookSpecificOutput" => {
      "hookEventName" => "PreToolUse",
      "permissionDecision" => decision[:action],
      "permissionDecisionReason" => decision[:reason]
    }
  }
  puts JSON.generate(output)
  exit 0
rescue StandardError => e
  # Fail closed: a broken guardrail should block, not wave everything through.
  warn "Guardrail error, blocking to be safe: #{e.message}"
  exit 2
end
