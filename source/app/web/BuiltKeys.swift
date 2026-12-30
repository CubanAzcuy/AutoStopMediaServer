import CoreBasics

// Where the other platforms have the keys that BuildKeysPlugin wrote into the build. A web build is public to whoever can open it, so it has
// none: it asks `ServiceKeys`, which today answers "not available". The bad ending reports also need a TCP connection to Gmail, which a page
// can't open.

var builtTraktClientId: String { webServiceKeys.key(for: .traktClientId) ?? "" }
var builtTraktClientSecret: String { webServiceKeys.key(for: .traktClientSecret) ?? "" }
var builtApifyToken: String { webServiceKeys.key(for: .apify) ?? "" }
var builtReportsEmail: String { webServiceKeys.key(for: .reportEmailAddress) ?? "" }
var builtReportsGmailAppPassword: String { webServiceKeys.key(for: .reportEmailPassword) ?? "" }
