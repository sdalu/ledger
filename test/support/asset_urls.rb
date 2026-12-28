# frozen_string_literal: true

# What the tests of the files of public/ share: the URLs a page links
# them by, and the immutable answer they are sent with.
module AssetUrls
    PUBLIC = File.expand_path("../../public", __dir__)
    KEPT = "public, max-age=31536000, immutable"

    # The URL of the file `name` ("viewer", "css") a page body links, or
    # nil.
    def linked(body, stem, ext, prefix = "")
        body[%r{(?:href|src)="(#{prefix}/assets/#{stem}\.\h{16}\.#{ext})"}, 1]
    end

    # The URL the index links the file `stem`.`ext` by.
    def index_link(stem, ext)
        https "/"
        linked(last_response.body, stem, ext)
    end

    # `path` asked of a client that accepts gzip.
    def compressed(path)
        https path, :get, nil, "HTTP_ACCEPT_ENCODING" => "gzip"
    end

    # The viewer's own pages and files, compressed as config.ru does.
    def compressing
        @app = LedgerViewer::Compress.wrap(@app)
    end
end
