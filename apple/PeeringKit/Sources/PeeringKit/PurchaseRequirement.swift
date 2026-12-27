/// Which installs had the app while it was free. What follows from it is decided in ``Entitlement``.
public enum PurchaseRequirement {
    /// The first build that sells access. The release that introduces the paywall must be numbered at or above this.
    public static let firstPaywalledBuild = 202_612_220

    /// Only the production store states a real first build: sandbox and TestFlight answer "1.0", which would let App Review past the paywall.
    public static func predatesPaywall(originalBuild: String, isProduction: Bool) -> Bool {
        guard isProduction, let major = originalBuild.split(separator: ".").first, let build = Int(major) else { return false }
        return build < firstPaywalledBuild
    }
}
