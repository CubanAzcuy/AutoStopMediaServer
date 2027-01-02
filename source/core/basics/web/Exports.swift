// The web app's `Data`, `JSONDecoder`, `JSONEncoder` and `Date`: FoundationEssentials has them
// without ICU. The rest of this folder is what else the shared code uses, over the browser's own
// `Intl`. See ../foundation.
@_exported import FoundationEssentials

@_exported import func WASILibc.atan2
@_exported import func WASILibc.cos
@_exported import func WASILibc.hypot
// The maths Foundation brings along. FoundationEssentials' own `pow` is for `Decimal`.
@_exported import func WASILibc.pow
@_exported import func WASILibc.sin
