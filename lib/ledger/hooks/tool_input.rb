# frozen_string_literal: true

module Ledger
    module Hooks
        # A field of the tool call a hook is shown: the Bash command, a
        # delegate's prompt.
        #
        #     ToolInput.text(payload, "command") # => "git status"
        module ToolInput
            module_function

            # The text of KEY in the call's input; "" when the input or
            # the key is missing.
            def text(payload, key)
                input = payload["tool_input"]
                input.is_a?(Hash) ? input[key].to_s : ""
            end
        end
    end
end
