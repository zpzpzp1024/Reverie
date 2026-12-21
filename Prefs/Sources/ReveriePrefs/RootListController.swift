import Preferences

final class RootListController: PSListController {
    private var ruleSpecifierIDs: [String] {
        ["wakeOnCharge", "sleepOnUnplug", "休眠规则", "sleepOnlyWhenLocked", "sleepWithCarPlay",
         "车机网络", "wifiSSID", "wifiPassword"]
    }

    private var carWiFiCells: [JinxCell] {
        [
            GroupCell(
                name: "车机网络",
                footerText: "解锁后自动打开 Wi-Fi 与蓝牙，并连接下面的网络以恢复 CarPlay。留空则不主动连接，交给系统自动重连。"
            ),
            TextCell(name: "网络名称 (SSID)", key: "wifiSSID", defaultValue: "", isSecure: false),
            TextCell(name: "密码", key: "wifiPassword", defaultValue: "", isSecure: true)
        ]
    }
    
    private var ruleCells: [JinxCell] {
        [
            ToggleCell(name: "接上电源时唤醒", key: "wakeOnCharge", defaultValue: true),
            ToggleCell(name: "拔掉电源时休眠", key: "sleepOnUnplug", defaultValue: true),
            GroupCell(
                name: "休眠规则",
                footerText: "Reverie 只在设备闲置时进入休眠。休眠时会关闭 Wi-Fi 与蓝牙，唤醒后自动恢复，无线 CarPlay 会在唤醒后重新连接。"
            ),
            ToggleCell(name: "仅在锁屏时休眠", key: "sleepOnlyWhenLocked", defaultValue: true),
            ToggleCell(name: "使用 CarPlay 时也休眠", key: "sleepWithCarPlay", defaultValue: false)
        ]
    }
    
    override var specifiers: NSMutableArray? {
        get {
            if let specifiers = value(forKey: "_specifiers") as? NSMutableArray {
                return specifiers
            }
            
            var specifiers: NSMutableArray = .init()
            
            SpecifierFactory.add([
                GroupCell(
                    name: "通用",
                    footerText: "接上电源自动退出休眠，拔掉电源后自动休眠。适用于长期放在车里的设备。"
                ),
                ToggleCell(name: "启用", key: "isEnabled", defaultValue: true)
            ], to: &specifiers, in: self)
            
            if PrefsHelper.getValue(for: "isEnabled", fallback: true) as? Bool == true {
                SpecifierFactory.add(ruleCells, to: &specifiers, in: self)
                SpecifierFactory.add(carWiFiCells, to: &specifiers, in: self)
            }
            
            SpecifierFactory.add([
                GroupCell(
                    name: "操作",
                    footerText: "休眠后连按音量减 5 次可强制唤醒，屏幕会亮起并解锁。"
                ),
                ButtonCell(name: "立即休眠", action: #selector(Self.sleepDart))
            ], to: &specifiers, in: self)
            
            setValue(specifiers, forKey: "_specifiers")
            return specifiers
        }
        
        set { super.specifiers = newValue }
    }
    
    override func viewDidLoad() {
        super.viewDidLoad()
        
        Metadata.developer = "Paisseon"
        Metadata.package = "lilliana.reverie"
        Metadata.tweakName = "Reverie"
        
        navigationItem.rightBarButtonItem = UIBarButtonItem(
            title: "应用",
            style: .done,
            target: self,
            action: #selector(respring)
        )
        
        table.tableHeaderView = HeaderView(style: .default, reuseIdentifier: "HeaderCell")
    }
    
    override func setPreferenceValue(_ value: Any, specifier: PSSpecifier) {
        super.setPreferenceValue(value, specifier: specifier)
        
        guard specifier.identifier == "isEnabled" else {
            return
        }
        
        if value as? Bool == true {
            var newSpecifiers: NSMutableArray = .init()

            SpecifierFactory.add(ruleCells, to: &newSpecifiers, in: self)
            SpecifierFactory.add(carWiFiCells, to: &newSpecifiers, in: self)

            self.insertContiguousSpecifiers(newSpecifiers as? [Any], afterSpecifierID: "isEnabled", animated: true)
        } else {
            let hiddenIDs: [Any] = self.specifiers(forIDs: ruleSpecifierIDs)
            self.removeContiguousSpecifiers(hiddenIDs, animated: true)
        }
        
        table.tableHeaderView = HeaderView(style: .default, reuseIdentifier: nil)
    }
    
    @objc private func respring() {
        PrefsHelper.write()
        PrefsHelper.respring(withView: view)
    }
    
    @objc private func sleepDart() {
        CFNotificationCenterPostNotification(
            CFNotificationCenterGetDarwinNotifyCenter(),
            CFNotificationName("lilliana.reverie.external" as CFString),
            nil,
            nil,
            true
        )
    }
}
