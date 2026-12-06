import AppKit

setvbuf(stdout, nil, _IONBF, 0)

// 命令行辅助：--set-default 把自己设为默认打开方式，--check-default 查看当前默认程序
if CommandLine.arguments.contains("--set-default") {
    var result = DefaultHandler.apply()
    Thread.sleep(forTimeInterval: 1.0)
    DefaultHandler.verify(&result)
    for type in result.confirmed { print("OK   \(type)") }
    for item in result.mismatched { print("KEEP \(item.type) -> \(item.handler)") }
    print("---")
    print(DefaultHandler.summaryLine())
    exit(result.isComplete ? 0 : 1)
}

if CommandLine.arguments.contains("--check-default") {
    print(DefaultHandler.summaryLine())
    exit(0)
}

let application = NSApplication.shared
let delegate = AppDelegate()
application.delegate = delegate
application.setActivationPolicy(.regular)
application.run()
