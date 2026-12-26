# frozen_string_literal: true

require_relative "tree_actions"

# What the tests of the ledger page's pane share: the parents fixture's
# ledger with its asks (TreeActions), the pane of an item as the page
# fetches it, and the forms in it as the page's script posts them.
module PanePage
    include TreeActions

    FORM = %r{<form [^>]*>.*?</form>}m
    INPUT = /<input type="hidden" name="([^"]*)" value="([^"]*)"/

    # The fragment of item `id`, signed in.
    def pane(id)
        https "/l/#{@lid}/pane/#{id}"
        last_response.body
    end

    # The forms of `html` that carry `attribute` (a string the opening tag
    # holds), whole.
    def forms(html, attribute)
        html.scan(FORM).select { it[/\A<form [^>]*>/].include?(attribute) }
    end

    # The one form of the fragment that carries `attribute`.
    def form_of(html, attribute)
        found = forms(html, attribute)
        assert_equal 1, found.length, "forms holding #{attribute}"
        found.first
    end

    # The hidden fields of a form, as [[name, value]].
    def hidden(form) = form.scan(INPUT)

    # What the page's script posts for `markup` (a form of the fragment)
    # once the user filled `fields` ([[name, value]]): its hidden fields,
    # then those.
    def post_form(markup, fields = [])
        action = markup[/action="([^"]*)"/, 1]
        body = URI.encode_www_form(hidden(markup) + fields)
        https(action, :post, body, form)
    end

    # The first <option> value of the select named `name`.
    def first_option(form, name)
        select = form[%r{<select[^>]*name="#{name}"[^>]*>(.*?)</select>}m, 1]
        select[/value="([^"]*)"/, 1]
    end
end
