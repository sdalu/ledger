# frozen_string_literal: true

require "digest"

require_relative "icons"

module LedgerViewer
    module Render
        # The files of public/ as the viewer serves them, each under a
        # name that carries a digest of the bytes it is served with
        # (viewer.0123456789abcdef.css): a browser keeps it for good, and
        # a changed file is another name. A script's icon slots are filled
        # (SLOTS) and the root-relative URLs a stylesheet or a script
        # writes in an attribute get the prefix the pages' do (Mount), so
        # the digest is of the bytes the browser receives.
        class Assets
            Asset = Data.define(:type, :body)

            SLOTS = { "__ICON_X__" => "x",
                      "__ICON_MAXIMIZE__" => "maximize-2" }.freeze
            TYPES = { ".css" => "text/css; charset=utf-8",
                      ".js" => "text/javascript; charset=utf-8",
                      ".svg" => "image/svg+xml" }.freeze
            DIGEST = 16
            # The path the files are served under, and what a served
            # name is made of: the stem, the digest, the extension.
            PATH = "/assets/"
            SERVED = /\A(?<stem>[\w-]+)\.(?<digest>[0-9a-f]{#{DIGEST}})
                      (?<ext>\.[a-z]+)\z/x

            # `dir` holds the files; `prefix`, the path the viewer is
            # served under (Config#prefix).
            def initialize(dir, prefix: "")
                @prefix = prefix
                @served = {}
                @names = {}
                Dir.children(dir).sort.each { add(dir, it) }
                @served.freeze
                @names.freeze
            end

            # The root-relative URL of the file `name` of public/.
            def url(name) = "#{PATH}#{@names.fetch(name)}"

            # The Asset served under `served` (the last part of its URL),
            # or nil.
            def find(served) = @served[served]

            private

            def add(dir, file)
                type = TYPES[File.extname(file)] or return
                text = File.read(File.join(dir, file), encoding: "UTF-8")
                body = type.start_with?("text/") ? written(text) : text
                served = name(file, body)
                @names[file] = served
                @served[served] = Asset.new(type:, body:)
            end

            def name(file, body)
                digest = Digest::SHA256.hexdigest(body)[0, DIGEST]
                ext = File.extname(file)
                "#{File.basename(file, ext)}.#{digest}#{ext}"
            end

            def written(text)
                filled = SLOTS.reduce(text) do |out, (slot, icon)|
                    out.gsub(slot, Icons.icon(icon))
                end
                Mount.prefixed(filled, @prefix)
            end
        end
    end
end
