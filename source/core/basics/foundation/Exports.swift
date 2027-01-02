// What the shared code takes from Foundation (`Data`, `JSONDecoder`, `JSONEncoder`, `Date`,
// `NSLock`, `Locale`): it imports this module instead, since a web app must get these from
// somewhere else (../web).
@_exported import Foundation
