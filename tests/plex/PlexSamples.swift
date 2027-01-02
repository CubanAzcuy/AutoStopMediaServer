// swiftlint:disable line_length - test fixtures and expected output, kept as they are on the wire or the screen
/// Hand-written replies in Plex's shape; every title, id and address is made up.
enum PlexSamples {
    static let identity = """
            {"MediaContainer": {"size": 0, "claimed": true, "apiVersion": "1.1.1",
              "machineIdentifier": "machine-placeholder", "version": "1.41.0.1234-abcdef"}}
        """

    /// Two movies: one with everything, one with little (no year, no summary, no Media ids).
    static let movies = """
            {"MediaContainer": {"size": 2, "totalSize": 2, "offset": 0, "allowSync": true,
              "librarySectionID": 1, "librarySectionTitle": "Films",
              "Metadata": [
                {"ratingKey": "101", "key": "/library/metadata/101", "type": "movie", "title": "The Paper Lantern",
                 "year": 2011, "contentRating": "PG", "rating": 7.4, "audienceRating": 8.1, "duration": 5400000,
                 "thumb": "/library/metadata/101/thumb/1", "art": "/library/metadata/101/art/1",
                 "Media": [{"id": 501, "videoResolution": "1080", "bitrate": 9000, "container": "mkv",
                   "width": 1920, "height": 1080, "optimizedForStreaming": 0,
                   "Part": [{"id": 601, "key": "/library/parts/601/1/file.mkv", "exists": true,
                     "Stream": [
                       {"id": 701, "streamType": 1, "codec": "hevc", "width": 1920, "height": 1080, "default": true,
                        "DOVIPresent": 1, "DOVIProfile": 8, "DOVIBLCompatID": 1, "DOVIELPresent": "0", "colorTrc": "smpte2084"},
                       {"id": 702, "streamType": 2, "codec": "eac3", "channels": 6, "languageCode": "eng", "default": "1"},
                       {"id": 703, "streamType": 3, "codec": "srt", "languageCode": "fra", "forced": 1,
                        "key": "/library/streams/703"}
                     ]}]}],
                 "Genre": [{"id": 1, "filter": "genre=1", "tag": "Drama"}],
                 "Guid": [{"id": "imdb://tt0000101"}, {"id": "tmdb://101"}],
                 "Role": [{"id": 9, "tag": "Ada Example", "role": "Keeper", "thumb": "https://images.example/ada.jpg"}],
                 "someFutureKey": {"nested": [1, 2, 3]}},
                {"ratingKey": "102", "type": "movie", "title": "Élite Harbour",
                 "Media": [{"Part": [{}]}], "Genre": [{"tag": "Comedy"}], "Guid": [{"id": "imdb://"}]}
              ]}}
        """

    static let episodes = """
            {"MediaContainer": {"size": 2, "key": "200", "mixedParents": true,
              "Metadata": [
                {"ratingKey": "201", "type": "episode", "title": "Pilot", "index": 1, "parentIndex": 1,
                 "parentRatingKey": "210", "grandparentRatingKey": "200", "grandparentTitle": "Night Ferry",
                 "grandparentThumb": "/library/metadata/200/thumb/1", "thumb": "/library/metadata/201/thumb/1?width=320",
                 "viewCount": 1, "skipParent": false},
                {"ratingKey": "202", "type": "episode", "title": "Low Tide", "index": 2, "parentIndex": 1,
                 "grandparentRatingKey": "200", "viewOffset": 61000}
              ]}}
        """

    /// plex.tv's list is a bare array. The second is a player, with nulls and no connections.
    static let resources = """
            [
              {"name": "Attic Server", "clientIdentifier": "server-placeholder", "provides": "server", "owned": true,
               "accessToken": "token-placeholder", "productVersion": "1.41.0", "presence": true,
               "connections": [
                 {"protocol": "https", "address": "192.0.2.10", "port": 32400, "uri": "https://attic.plex.example:32400",
                  "local": true, "relay": false, "IPv6": false},
                 {"protocol": "https", "address": "203.0.113.5", "port": 443, "uri": "https://relay.plex.example",
                  "local": 0, "relay": 1}
               ]},
              {"name": "Bedroom Player", "clientIdentifier": "player-placeholder", "provides": null,
               "owned": "0", "accessToken": null, "connections": null}
            ]
        """
}
