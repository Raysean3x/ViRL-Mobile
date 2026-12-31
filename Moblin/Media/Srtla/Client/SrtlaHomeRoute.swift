struct SrtlaHomeRoute {
    private var steadySince: ContinuousClock.Instant?
    private var wasUnsteady = false

    mutating func reset() {
        self = SrtlaHomeRoute()
    }

    mutating func shouldUseOnlyHome(isRegistered: Bool, isSteady: Bool,
                                    now: ContinuousClock.Instant) -> Bool
    {
        guard isRegistered else {
            reset()
            return false
        }
        guard isSteady else {
            steadySince = nil
            wasUnsteady = true
            return false
        }
        guard wasUnsteady else {
            return true
        }
        let steadySince = steadySince ?? now
        self.steadySince = steadySince
        if steadySince.duration(to: now) >= .seconds(3) {
            reset()
            return true
        }
        return false
    }
}
