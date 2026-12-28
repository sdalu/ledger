# frozen_string_literal: true

module LedgerViewer
    # The files of public/ (Render::Assets): GET /assets/NAME, where NAME
    # carries a digest of the file's bytes, so that it is sent to be kept
    # for good (Headers::ASSET). Open to anyone, as the pages that
    # sign a user in link them: they are the viewer's own code, and
    # nothing of a ledger. A name the viewer does not hold, a digest that
    # is not the file's now included, is a 404. A Sinatra extension
    # registered on Web, whose `not_found` it uses.
    module AssetFiles
        def self.registered(app)
            app.helpers Helpers
            app.set :static, false
            app.get(%r{#{Render::Assets::PATH}([^/]+)}) do |served|
                asset = settings.renderer.assets.find(served) or not_found
                headers Headers::ASSET
                content_type asset.type
                asset.body
            end
        end

        # What the filter and the templates use.
        module Helpers
            # Whether the request is for a file of public/.
            def asset_path?
                request.path_info.start_with?(Render::Assets::PATH)
            end

            # The URL of the file `name` of public/, as a page links it.
            def asset(name) = settings.renderer.assets.url(name)
        end
    end
end
