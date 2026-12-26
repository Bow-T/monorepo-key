// KeycodeOnlyAppTests.swift
// -------------------------
// iOS Simulator, máy ảo (Parallels/VMware/UTM/VirtualBox) và app điều khiển máy từ xa
// (Remote Desktop, AnyDesk, TeamViewer…) chỉ đọc MÃ PHÍM của sự kiện: mọi ký tự bộ gõ
// gửi thay (virtualKey 0 = A + chuỗi Unicode) đều thành "a" -> gõ gì cũng ra "aaa".
// Ở đó bộ gõ phải nhả tay.

import Testing
@testable import BowGoApp

@Suite("App chỉ đọc mã phím (Simulator / máy ảo / remote)")
struct KeycodeOnlyAppTests {

    @Test("Simulator, máy ảo, remote desktop: bộ gõ nhả phím")
    func keycodeOnlyAppsPassThrough() {
        for id in ["com.apple.iphonesimulator",
                   "com.parallels.desktop.console", "com.parallels.winapp.notepad",
                   "com.vmware.fusion", "com.utmapp.UTM", "com.osy.UTM",
                   "org.virtualbox.app.VirtualBoxVM", "codes.rambo.VirtualBuddy",
                   "com.microsoft.rdc.macos", "com.apple.ScreenSharing",
                   "com.apple.RemoteDesktop",
                   "com.philandro.anydesk", "com.teamviewer.TeamViewer",
                   "com.carriez.rustdesk", "tv.parsec.www", "com.p5sys.jump.mac.viewer",
                   "com.edovia.screens5.mac", "com.realvnc.vncviewer",
                   "com.citrix.receiver.nomas", "com.vmware.horizon",
                   "com.deskin.client", "com.youqu.todesk.mac",
                   "com.carriez.RustDesk", "com.nomachine.nxdock",
                   "com.splashtop.stb.macosx", "com.omnissa.horizon.client.mac",
                   "com.amazon.workspaces", "com.moonlight-stream.Moonlight",
                   "com.genymobile.player", "com.now.gg.BlueStacks"] {
            #expect(EventTapController.passesKeysThrough(id), "\(id)")
        }
    }

    @Test("Android emulator / QEMU chạy trần, không có bundle id: nhận ra bằng tên file chạy")
    func bareExecutablesPassThrough() {
        for name in ["qemu-system-aarch64", "qemu-system-x86_64", "DeskIn_Service"] {
            let id = EventTapController.appID(bundleID: nil, executable: name)
            #expect(id.map(EventTapController.passesKeysThrough) == true, "\(name)")
        }
    }

    @Test("Có bundle id thì dùng bundle id, không nhìn tên file chạy")
    func bundleIDWins() {
        #expect(EventTapController.appID(bundleID: "com.apple.TextEdit",
                                         executable: "qemu-system-aarch64") == "com.apple.TextEdit")
        #expect(EventTapController.appID(bundleID: nil, executable: nil) == nil)
    }

    @Test("App thường vẫn được gõ thay")
    func othersStillTyped() {
        for id in ["com.apple.TextEdit", "com.google.Chrome", "com.microsoft.VSCode",
                   "com.microsoft.Word", "com.apple.Terminal", "com.google.android.studio",
                   "node", ""] {
            #expect(!EventTapController.passesKeysThrough(id), "\(id)")
        }
    }

    @Test("Id gần giống tiền tố nhưng là app khác: không bị nhả")
    func lookalikesNotPassedThrough() {
        for id in ["com.microsoft.Excel", "com.microsoft.rdc", "com.apple.Screen",
                   "com.apple.ScreenTime", "com.vmware", "com.teamviewer", "com.apple.iphone",
                   "tv.parsec", "com.citrix.Workspace"] {
            #expect(!EventTapController.passesKeysThrough(id), "\(id)")
        }
    }
}
