import AppKit
import ServiceManagement
import VegaCore

extension AppDelegate {
    private var handledSchemes: [String] {
        let current = Bundle.main.bundleURL.resolvingSymlinksInPath().path
        return ["https", "http"].filter { defaultVega(for: $0)?.resolvingSymlinksInPath().path == current }
    }

    @objc func uninstallVega() {
        let alert = NSAlert()
        let app = Bundle.main.bundleURL
        let installation = Uninstall.installation(of: app)
        alert.messageText = "Uninstall Vega?"
        switch installation {
        case .homebrew:
            alert.informativeText = "Vega will use Homebrew to uninstall the app and remove its Homebrew registration. You don’t need to open Terminal."
        case .standalone:
            alert.informativeText = "Vega will move the app to the Trash."
        case .separateCopy:
            alert.informativeText = "Homebrew manages a different copy of Vega. Only this copy will move to the Trash."
        case .uncertain:
            showHomebrewHelp("Vega found incomplete Homebrew records. To avoid removing the wrong app, automatic removal has stopped.", erase: false)
            return
        }
        alert.informativeText += "\n\n" + app.path
        if installation != .separateCopy {
            alert.informativeText += "\n\nVega will turn off launch at login."
        }
        let deleteData = NSButton(checkboxWithTitle: "Also delete all Vega data", target: nil, action: nil)
        deleteData.state = .off
        let options = NSStackView()
        options.orientation = .vertical
        options.alignment = .leading
        options.spacing = 12
        let browsers = allBrowsers()
        let picker = NSPopUpButton(frame: NSRect(x: 0, y: 0, width: 330, height: 26))
        if !handledSchemes.isEmpty {
            guard !browsers.isEmpty else {
                showUninstallError("Choose another default web browser in System Settings → Desktop & Dock first.")
                return
            }
            alert.informativeText += "\n\nChoose a new default web browser and confirm the change when macOS asks."
            picker.setAccessibilityLabel("New default web browser")
            for browser in browsers {
                let item = NSMenuItem(title: browser.name, action: nil, keyEquivalent: "")
                item.image = browser.icon
                picker.menu?.addItem(item)
            }
            picker.selectItem(at: browsers.firstIndex { $0.bundleID == selectedBundleID } ?? 0)
            options.addArrangedSubview(picker)
            picker.widthAnchor.constraint(equalToConstant: 330).isActive = true
        }
        options.addArrangedSubview(deleteData)
        options.setFrameSize(options.fittingSize)
        alert.accessoryView = options
        alert.addButton(withTitle: "Cancel")
        alert.addButton(withTitle: "Uninstall Vega").hasDestructiveAction = true
        NSApp.activate(ignoringOtherApps: true)
        let response = alert.runModal()
        guard response == .alertSecondButtonReturn else { return }
        let erase = deleteData.state == .on
        if erase {
            let confirm = NSAlert()
            confirm.alertStyle = .warning
            confirm.messageText = "Delete all Vega data?"
            confirm.informativeText = """
            This removes your rules, shortcuts, settings, saved profile names and caches for all copies of Vega in your macOS account. Your browsers and their profiles are untouched.
            """
            confirm.addButton(withTitle: "Cancel")
            confirm.addButton(withTitle: "Delete Data & Continue").hasDestructiveAction = true
            guard confirm.runModal() == .alertSecondButtonReturn else { return }
        }
        let index = picker.indexOfSelectedItem
        let replacement = browsers.indices.contains(index) ? browsers[index].url : nil
        finishUninstall(replacement: replacement, schemes: handledSchemes,
                        installation: installation, erase: erase)
    }

    private func finishUninstall(replacement: URL?, schemes: [String], installation: Uninstall.Installation, erase: Bool) {
        // macOS may switch both schemes after a single approval.
        if let scheme = schemes.first(where: { defaultVega(for: $0) != nil }), let replacement {
            NSWorkspace.shared.setDefaultApplication(at: replacement, toOpenURLsWithScheme: scheme) { error in
                DispatchQueue.main.async {
                    guard error == nil else {
                        self.showUninstallError("Vega couldn't change the default browser. Choose another browser in System Settings → Desktop & Dock and try again.")
                        return
                    }
                    self.finishUninstall(replacement: replacement, schemes: schemes.filter { $0 != scheme },
                                         installation: installation, erase: erase)
                }
            }
            return
        }
        guard handledSchemes.isEmpty else {
            showUninstallError("Vega is still the default browser. Choose another browser in System Settings → Desktop & Dock and try again.")
            return
        }
        guard Uninstall.installation(of: Bundle.main.bundleURL) == installation else {
            showUninstallError("The installation changed. Please try again.")
            return
        }
        do {
            let login = SMAppService.mainApp
            if installation != .separateCopy && (login.status == .enabled || login.status == .requiresApproval) {
                try login.unregister()
            }
            if case .homebrew(let brew) = installation {
                do {
                    try uninstallWithHomebrew(brew, erase: erase)
                } catch {
                    showHomebrewHelp("Vega couldn’t start Homebrew.", erase: erase)
                }
                return
            }
            let app = Bundle.main.bundleURL
            guard app.pathExtension == "app", Bundle(url: app)?.bundleIdentifier == ownID else {
                showUninstallError("Couldn’t locate the running Vega app. Quit Vega and remove it in Finder.")
                return
            }
            try FileManager.default.trashItem(at: app, resultingItemURL: nil)
            completeRemoval(erase: erase)
        } catch {
            showUninstallError(error.localizedDescription)
        }
    }

    private func uninstallWithHomebrew(_ brew: URL, erase: Bool) throws {
        let process = Uninstall.process(brew: brew, deleteData: erase)
        let progress = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 320, height: 84),
                               styleMask: [.titled], backing: .buffered, defer: false)
        progress.title = "Uninstalling Vega with Homebrew…"
        let indicator = NSProgressIndicator(frame: NSRect(x: 24, y: 32, width: 272, height: 20))
        indicator.isIndeterminate = true
        progress.contentView?.addSubview(indicator)
        process.terminationHandler = { task in
            DispatchQueue.main.async {
                progress.orderOut(nil)
                self.statusItem.button?.isEnabled = true
                guard task.terminationStatus == 0,
                      !FileManager.default.fileExists(atPath: Bundle.main.bundlePath) else {
                    self.showHomebrewHelp("Homebrew couldn’t finish automatically.", erase: erase)
                    return
                }
                self.completeRemoval(erase: erase)
            }
        }
        try process.run()
        statusItem.button?.isEnabled = false
        progress.center()
        progress.makeKeyAndOrderFront(nil)
        indicator.startAnimation(nil)
    }

    private func completeRemoval(erase: Bool) {
        if erase {
            UserDefaults.standard.removePersistentDomain(forName: ownID)
            do {
                let library = try FileManager.default.url(for: .libraryDirectory, in: .userDomainMask,
                                                          appropriateFor: nil, create: false)
                try Uninstall.removeCaches(in: library)
            } catch {
                let warning = NSAlert()
                warning.messageText = "Some Vega cache files could not be removed"
                warning.informativeText = error.localizedDescription
                warning.runModal()
            }
        }
        NSApp.terminate(nil)
    }

    private func showHomebrewHelp(_ reason: String, erase: Bool) {
        let alert = NSAlert()
        let command = Uninstall.command(deleteData: erase)
        alert.messageText = "Couldn’t finish uninstalling Vega"
        alert.informativeText = reason + "\n\nTo remove the Homebrew installation manually, choose another default browser if needed, quit Vega and run this command in Terminal."
        let field = NSTextField(labelWithString: command)
        field.isSelectable = true
        field.sizeToFit()
        alert.accessoryView = field
        alert.addButton(withTitle: "Close")
        alert.addButton(withTitle: "Copy Command")
        if alert.runModal() == .alertSecondButtonReturn {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(command, forType: .string)
        }
    }

    private func showUninstallError(_ message: String) {
        let alert = NSAlert()
        alert.messageText = "Couldn’t finish uninstalling Vega"
        alert.informativeText = message
        alert.runModal()
    }
}
