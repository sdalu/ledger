# frozen_string_literal: true

require_relative "item_code"
require_relative "text"

module LedgerViewer
    module Render
        # A row of a list on the ledger page, or with `card` a card whose
        # text is its heading. `kase` is the
        # facets under a card's head, `fold` ready-made markup after its
        # meta, `state` a status tag of its own before the id tag,
        # `tag_tip` what the status (else the tag) means, said on hover,
        # `run` the icon of a piece being worked on (Running), after a
        # card's status, and `why` the icon to the links page, after the
        # id tag, and `by` the chip of an obsolete piece's successor,
        # before it, and `lead` what opens a piece's card (Lead): under
        # a card's head, before its facets.
        class Entry
            Spec = Data.define(
                :cls, :tag, :text, :meta, :evidence, :done, :card, :anchor,
                :extra, :tag_tip, :detail, :state, :kase, :fold, :why, :by,
                :run, :lead
            )
            BLANK = Spec.new(
                cls: "", tag: "", text: "", meta: "", evidence: "", done: "",
                card: false, anchor: "", extra: "", tag_tip: "", detail: "",
                state: "", kase: "", fold: "", why: "", by: "", run: "",
                lead: ""
            )

            def initialize(scope) = @scope = scope

            def html(**fields)
                spec = BLANK.with(**fields)
                @scope.partial(
                    "ledger/entry",
                    { cls: spec.cls, card: spec.card, text: spec.text,
                      anchor: anchor(spec), tags: heads(spec),
                      extra: spec.extra, kase: under(spec),
                      detail: detail(spec), rest: rest(spec, plain: true) }
                )
            end

            # A card's contents under its head: the facets, the detail and
            # what follows it, for a card drawn in another frame (a row
            # that opens into its card).
            def body(**fields)
                spec = BLANK.with(**fields)
                "#{under(spec)}#{detail(spec)}#{rest(spec)}"
            end

            private

            # The lead, then the facets.
            def under(spec) = "#{spec.lead}#{spec.kase}"

            def anchor(spec)
                spec.anchor.empty? ? "" : %( id="#{spec.anchor}")
            end

            # The tags, the successor's chip `by` beside them, the why icon.
            def heads(spec)
                by = spec.by.empty? ? "" : succ(spec.by)
                "#{tags(spec)}#{by}#{spec.why}"
            end

            def succ(chip)
                ' <span class="succ"><span aria-hidden="true">→</span> ' \
                    "<span class=\"visually-hidden\">obsoleted by</span> " \
                    "#{chip}</span>"
            end

            # The id tag, with the status's tag before it.
            def tags(spec)
                id = spec.tag.empty? ? "" : own(spec.tag)
                return card_tags(spec, id) if spec.card && status?(spec)
                return stated(spec, id) unless spec.state.empty?
                return id if spec.tag.empty? || spec.tag_tip.empty?

                tipped(spec)
            end

            def card_tags(spec, id) = "#{folded(spec)} #{spec.run} #{id}"

            def tipped(spec)
                attrs, box = @scope.tip(spec.tag_tip)
                own(spec.tag, attrs) + box
            end

            # A row's own tag: its item's code, inert (the row is the item),
            # else a chip of the words.
            def own(tag, attrs = "")
                return @scope.chip(tag, attrs) unless ItemCode.id?(tag)

                @scope.code(tag, inert: true, attrs:)
            end

            def status?(spec) = !spec.state.empty? && !spec.tag_tip.empty?

            # A card's status is a fold inside its own pill: the meaning
            # opens after the word, which it does not repeat.
            def folded(spec)
                tip = spec.tag_tip
                says = tip.include?(": ") ? tip.partition(": ").last : tip
                "<details class=\"tag status status-fold\"><summary>" \
                    "#{Text.escape(spec.state)}</summary>" \
                    "<span class=\"status-says\">#{Text.escape(says)}</span>" \
                    "</details>"
            end

            def stated(spec, id)
                tip = spec.tag_tip
                attrs, box = tip.empty? ? ["", ""] : @scope.tip(tip)
                "<span class=\"tag status\"#{attrs}>" \
                    "#{Text.escape(spec.state)}</span>#{box} #{id}"
            end

            def detail(spec)
                return "" if spec.detail.empty?

                para = %(<p class="detail">#{@scope.inline(spec.detail)}</p>)
                return para if under(spec).empty?

                "<details class=\"covers\"><summary>Technical scope</summary>" \
                    "#{para}</details>"
            end

            # The meta, the fold, then what is done when and the evidence;
            # a plain row, which has no facets, opens with the lead.
            def rest(spec, plain: false)
                [(spec.lead if plain && !spec.card), div("meta", "", spec.meta),
                 spec.fold,
                 div("evidence", "done when: ", spec.done),
                 div("evidence", "evidence: ", spec.evidence)].join
            end

            def div(cls, lead, text)
                return "" if text.empty?

                %(<div class="#{cls}">#{lead}#{@scope.inline(text)}</div>)
            end
        end
    end
end
