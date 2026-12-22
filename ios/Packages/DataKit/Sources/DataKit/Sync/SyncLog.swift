import OSLog

enum Log {
    static let sync = Logger(subsystem: "com.barishizm.atrox.datakit", category: "sync")
    static let data = Logger(subsystem: "com.barishizm.atrox.datakit", category: "data")
}
