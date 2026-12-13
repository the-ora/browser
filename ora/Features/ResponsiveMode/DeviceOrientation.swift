enum DeviceOrientation: String, CaseIterable {
    case portrait
    case landscape

    // Returns the other orientation.
    var toggled: DeviceOrientation {
        self == .portrait ? .landscape : .portrait
    }
}
