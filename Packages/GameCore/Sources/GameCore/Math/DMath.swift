// Owner: technical-architect (T-093). DMath moved to CoreContracts (T-041) so every simulation module can use it.
import CoreContracts

/// Kept so files that import only `GameCore` still see `DMath`. Same type as `CoreContracts.DMath`.
public typealias DMath = CoreContracts.DMath
