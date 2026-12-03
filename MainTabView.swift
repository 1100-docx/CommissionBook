//
//  MainTabView.swift
//
//  从原版 Views*.swift 按功能拆出来的（2026-12-03 拆，逻辑一行没改）。
//

import SwiftUI
import Charts
import PhotosUI
import UniformTypeIdentifiers

// MARK: - 底部标签栏（TabView）
// TabView 就是底下那一排「标签」，每个标签 = 一个页面。
// 写法：TabView { 页面A.tabItem { ... } ; 页面B.tabItem { ... } }

struct RootTabView: View {
    // 数据放在这儿（两个页面的共同「爸爸」），这样切来切去看到的是同一份
    @State private var items: [Commission] = Storage.load()

    // 锁：这个开关存在手机里，关掉 App 再开还记得
    @AppStorage("lockEnabled") private var lockEnabled = true
    // 后台模糊：切到后台时把内容糊住，免得被系统快照拍进后台卡片
    @AppStorage("blurInBackground") private var blurInBackground = true
    // 截止日提醒：开关（跟设置页共用同名 key）
    @AppStorage("deadlineReminders") private var deadlineReminders = true
    // 使用模式（2026-09-30 加）：设置页写的是同一个 key，
    // 那边一拨，这里立刻变，四个页面跟着重画。
    @AppStorage(ModeStore.key) private var appModeRaw = AppMode.buyer.rawValue
    private var appMode: AppMode { AppMode(rawValue: appModeRaw) ?? .buyer }

    // 「帮助在哪儿」这套提示（2026-10-01 加）。
    // ⚠️ 两个都是**新键** —— 老用户升级上来也会被补讲一次，底栏也会挂上那枚「新」。
    /// 帮助页看过没有 → 决定底栏「设置」那格挂不挂角标
    @AppStorage(HelpStore.seenKey) private var helpSeen = false
    /// 首启第二层「不会用？都在设置里」弹过没有
    @AppStorage(HelpStore.guideKey) private var guideShown = false
    /// 首启第一层「你是买家还是画师」问过没有（跟 App.swift 共用同一个 key）
    @AppStorage(ModeStore.chosenKey) private var modeChosen = false
    /// 当前页签（每一项都挂了 tag）—— 引导里点「现在去看」要**一步跳到设置页**
    @State private var tab = 0
    /// 帮助页：盖一层 sheets（状态放这儿，设置页、底栏角标、首启引导三处都够得着）
    @State private var showHelp = false
    /// 首启第二层那个弹窗要不要显示
    @State private var showGuide = false
    /// 点了「现在去看」、但帮助页还没掀开（等弹窗收完再掀）
    @State private var wantHelpAfterGuide = false
    /// 帮助 Sheet 真的出现在屏幕上了没有 —— 用来判断系统有没有把这次弹窗吞掉
    @State private var helpDidAppear = false
    /// 这一版隐私政策读过了没有（开屏那道门用，见 PrivacyGate.swift）
    @State private var privacyAgreed = PrivacyPolicy.agreed
    /// 开屏隐私门要不要显示
    @State private var showPrivacyGate = false
    /// 「你用这个 App 做什么？」那个模式弹窗要不要显示
    /// ⚠️ 2026-12-03 从窗口根挪进来 —— 挂在外面的层级比隐私门还高，会盖在政策上面。
    @State private var showModePicker = false
    /// 通知权限问过了没有（只在第一次问，问完记一笔）
    @AppStorage("notifyPermissionAsked") private var notifyAsked = false
    /// 开屏顺序走到哪一步了（见 `advanceLaunch()`）
    @State private var launchStep: LaunchStep = .privacy
    /// 当前模式那一摞：买家约的稿 / 画师接的单，各记各的
    private var modeItems: [Commission] { items.filter { $0.mode == appMode } }
    @State private var locked = false
    @State private var authenticating = false     // 防止连着弹两次刷脸界面
    // 只在「真的退到后台」之后自动弹一次刷脸。
    // 不加这个的话：刷脸界面一弹出来，App 会先变成非活跃/后台；
    // 你一点「取消」回来，scenePhase 又变回 active 且还锁着 → 又被自动弹一次，
    // 像鬼打墙一样永远出不来。
    @State private var shouldAutoPrompt = false
    @State private var openNote: String?          // 「用本 App 打开备份」的结果提示
    @Environment(\.scenePhase) private var scenePhase

    private static let guideMessage = "功能会越加越多，怕你摸不着 —— 每个功能干啥用、从哪儿点进去，都写在「设置 → 帮助」里，一条就两句话。"

    /// 开屏那五件事的先后（2026-12-03 加）。
    ///
    /// ⚠️ 起因：逸风说「顺序乱了，应该开屏显示隐私政策，依次是别的」。
    ///    原来这四样东西各自为政、同时往外弹：
    ///      · 隐私门（RootTabView 里的 fullScreenCover）
    ///      · 模式弹窗（挂在 WindowGroup 根上，**层级比隐私门还高**，会盖住政策）
    ///      · 通知权限（App.init 里就问，劈头拦一下）
    ///      · 锁屏刷脸（onAppear 立刻弹，压在政策上面）
    ///    现在全部交给下面这台顺序机：**同一时刻只有一件事占着屏幕**，前一件收了才说下一件。
    private enum LaunchStep {
        case privacy    // ① 读隐私政策（读到底点 ✓）
        case unlock     // ② 解锁（开了锁屏保护才会走）
        case mode       // ③ 问买家 / 画师
        case notify     // ④ 问通知权限
        case guide      // ⑤ 「不会用？都在设置里」
        case done
    }

    /// 恢复结果提示的显示绑定
    private var restoreNoteBinding: Binding<Bool> {
        Binding(get: { openNote != nil }, set: { if !$0 { openNote = nil } })
    }

    /// 帮助页 Sheet
    @ViewBuilder private func helpSheet() -> some View {
        NavigationStack {
            HelpView(mode: appMode)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("完成") { showHelp = false }
                    }
                }
        }
        // 记一笔「真掀起来了」—— 后面靠它判断这次有没有被系统吞掉
        .onAppear { helpDidAppear = true }
        .onDisappear { helpDidAppear = false }
    }

    /// 锁屏 / 后台隐私遮罩（抽出来减轻编译器对 overlay 链的推断负担）
    @ViewBuilder private var lockOverlay: some View {
        ZStack {
            if locked {
                LockScreen(onFaceID: askUnlock)
                    .transition(.opacity)
            } else if lockEnabled && blurInBackground && scenePhase != .active {
                PrivacyBlur()
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.25), value: locked)
        .animation(.easeInOut(duration: 0.15), value: scenePhase)
    }

    /// 引导弹窗「现在去看」：这一下**只切页签**，别在同一个 tick 里再要 Sheet。
    ///
    /// ⚠️ 2026-12-03 修（逸风：「点击了现在就去看这个按钮不会自动跳转到帮助页面」）。
    ///    原来这里是「切页签 + 硬等 450ms 再掀 Sheet」，那个固定等待是靠猜的：
    ///      ① 切页签会重建 TabView 里的内容，同一个 tick 里再请求弹窗会被丢掉；
    ///      ② 弹窗自己的收起动画还没走完，系统也不接受新的 presentation；
    ///      ③ 450ms 这个数是老 iOS 上试出来的，换到 iOS 26 上不够长了。
    ///    现在改成**事件驱动**：切页签 → 等弹窗真的收完（onChange(showGuide)）→
    ///    再掀 Sheet，并且用 `helpDidAppear` 复核一次，真被吞了就再抬一次。
    private func openGuideFromAlert() {
        guideShown = true
        helpSeen = true
        wantHelpAfterGuide = true
        tab = 3
    }

    /// 弹窗收完之后，把欠着的那张帮助 Sheet 掀开（带一次兜底重试）
    private func openPendingHelpIfNeeded() {
        guard wantHelpAfterGuide else { return }
        wantHelpAfterGuide = false
        Task { @MainActor in
            // 一帧给 TabView 换完页，一帧给弹窗收尾
            try? await Task.sleep(nanoseconds: 350_000_000)
            helpDidAppear = false
            showHelp = true

            // 复核：系统要真把这次 presentation 吞了，就把开关放下再抬一次。
            // ⚠️ 只在这张 Sheet 还「欠着」的时候补（showHelp 还是 true）——
            //    要是用户在这 700ms 里自己把它关了，就别再给他弹回来。
            try? await Task.sleep(nanoseconds: 700_000_000)
            if showHelp, !helpDidAppear {
                showHelp = false
                try? await Task.sleep(nanoseconds: 150_000_000)
                showHelp = true
            }
        }
    }

    /// 底栏四页（从 body 抽出来，减轻整条修饰符链的推断负担）
    @ViewBuilder private var tabContent: some View {
        TabView(selection: $tab) {
            CommissionListView(items: $items, mode: appMode)
                .tabItem { Label("账本", systemImage: "list.bullet.rectangle") }
                .tag(0)

            ArtistListView(items: modeItems, allItems: $items, mode: appMode)
                .tabItem { Label(appMode.other, systemImage: "person.2") }
                .tag(1)

            // 统计页拿**全部**（含已归档）——归档只是收起来，不是没发生过
            StatsView(items: modeItems, mode: appMode)
                .tabItem { Label("统计", systemImage: "chart.pie") }
                .tag(2)

            SettingsView(onOpenHelp: {
                // 先掀 Sheet、再摘角标，两件事分开办，否则 Sheet 会被吞
                showHelp = true
                Task { @MainActor in helpSeen = true }
            }, onReminderTimeChanged: {
                Reminders.reschedule(items, enabled: deadlineReminders)
            })
            .tabItem { Label("设置", systemImage: "gear") }
            .badge(helpSeen ? nil : Text("新"))
            .tag(3)
        }
    }

    var body: some View {
        tabContent
            .onChange(of: items, perform: onItemsChanged)
            .task(loadReminders)
            .onChange(of: modeChosen, perform: onModeChosenChanged)
            .alert("不会用？都在设置里", isPresented: $showGuide) {
                Button("现在去看", action: openGuideFromAlert)
                Button("知道了", role: .cancel) { guideShown = true }
            } message: { Text(Self.guideMessage) }
            // 弹窗收完了 → 这时候才允许掀帮助（先切页签、再掀 Sheet，顺序不能反）
            .onChange(of: showGuide) { _, presented in
                if !presented { openPendingHelpIfNeeded() }
            }
            // 第一次打开：问买家 / 画师（2026-12-03 从窗口根挪进来，归顺序机管）
            .alert(String(localized: "你用这个 App 做什么？"), isPresented: $showModePicker) {
                Button(String(localized: "买家 · 我约别人画")) { chooseMode(.buyer) }
                Button(String(localized: "画师 · 别人找我画")) { chooseMode(.artist) }
            } message: {
                Text(String(localized: "随时可以在设置里改，不会动任何数据。"))
            }
            .onChange(of: deadlineReminders, perform: onDeadlineRemindersChanged)
            .onReceive(NotificationCenter.default.publisher(for: .dataRestored), perform: onDataRestored)
            .onOpenURL(perform: handleOpenURL)
            .alert("恢复备份", isPresented: restoreNoteBinding) {
                Button("好") { openNote = nil }
            } message: { Text(openNote ?? "") }
            .overlay { lockOverlay }
            // ⚠️ 锁屏不再「一出现就刷脸」（2026-12-03）：那是开屏顺序里的第②步，
            //    由 `advanceLaunch()` 决定什么时候叫。原来 `.onAppear(perform: lockNow)`
            //    会和隐私门抢同一个瞬间，刷脸界面直接压在隐私政策上面。
            .onChange(of: locked) { _, isLocked in
                if !isLocked { afterUnlock() }
            }
            .onChange(of: scenePhase, perform: onScenePhaseChanged)
            // 帮助 Sheet 挂在**最外层**（2026-12-03 挪这儿）。
            //    以前它夹在两个 .alert 中间：那是「同一个视图身上既挂 alert 又挂 sheet」，
            //    SwiftUI 在这种叠法下容易把弹窗请求丢掉 —— 症状正是「点了按钮没反应」。
            //    挂到最外圈以后，presenter 换成最稳定的那一层，切页签也不会把它带走。
            .sheet(isPresented: $showHelp, content: helpSheet)
            // 开屏隐私门（2026-12-03 加，见 PrivacyGate.swift）。
            // 全屏、不许下滑关掉，必须滚到底再点右上角那颗 ✓。
            // 它是开屏顺序的第①步 —— 挂最外层，保证压在所有东西上面。
            .fullScreenCover(isPresented: $showPrivacyGate, onDismiss: afterPrivacyGate) {
                PrivacyGateView {
                    PrivacyPolicy.markAgreed()
                    privacyAgreed = true
                    showPrivacyGate = false
                }
            }
            .onAppear(perform: advanceLaunch)
    }

    // MARK: - body 内联动作（抽成方法，避免 SwiftUI 推断超时）

    private func onItemsChanged(_ new: [Commission]) {
        Storage.save(new)
        Reminders.reschedule(new, enabled: deadlineReminders)
    }

    private func loadReminders() async {
        Reminders.reschedule(items, enabled: deadlineReminders)
    }

    private func onModeChosenChanged(_ chosen: Bool) {
        guard chosen else { return }
        if launchStep == .mode {
            // 开屏顺序走到第③步，用户刚选完 → 往下走
            launchStep = .notify
            advanceLaunch()
        } else if !guideShown {
            // 后来在设置里改的模式 —— 也给他看一眼引导
            scheduleGuide()
        }
    }

    // MARK: 开屏顺序机

    /// 从当前这一步往下走，直到走到一件需要用户动手的事为止。
    ///
    /// 顺序：隐私政策 → 解锁 → 选模式 → 通知权限 → 引导。已完成的事自动跳过，
    /// 所以老用户开 App 只会走到 `.guide`（大概率也早就看过了，那就直接进 App）。
    private func advanceLaunch() {
        switch launchStep {
        case .privacy:
            guard privacyAgreed else {
                showPrivacyGate = true          // 停在这儿，等 PrivacyGate 的 ✓
                return
            }
            launchStep = .unlock
            advanceLaunch()

        case .unlock:
            // 开了锁屏保护、设备也确实设了面容 / 密码，才需要刷卡
            guard lockEnabled, Biometrics.available(), !locked else {
                launchStep = .mode
                advanceLaunch()
                return
            }
            // ⚠️ 锁屏要**当场**盖上去，刷脸才延后。
            //    反过来的话（先等 400ms 再锁）会有一瞬间露出账本内容 —— 那是真漏。
            //    刷脸那一问得等全屏那扇门收完，同一个 tick 里要 LAContext 会被吞掉。
            locked = true
            shouldAutoPrompt = true
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 400_000_000)
                askUnlock()                     // 停在这儿，等 onChange(of: locked)
            }

        case .mode:
            guard !modeChosen else {
                launchStep = .notify
                advanceLaunch()
                return
            }
            showModePicker = true               // 停在这儿，等 onChange(of: modeChosen)

        case .notify:
            guard !notifyAsked else {
                launchStep = .guide
                advanceLaunch()
                return
            }
            notifyAsked = true
            launchStep = .guide
            // 等模式弹窗收完再让系统问权限（不然两个弹窗叠一起）
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 350_000_000)
                await Reminders.askPermission()
                try? await Task.sleep(nanoseconds: 250_000_000)
                advanceLaunch()
            }

        case .guide:
            launchStep = .done
            guard !guideShown else { return }
            scheduleGuide()

        case .done:
            break
        }
    }

    /// 把「不会用？都在设置里」这层引导排上（等前面所有弹窗都收干净）
    private func scheduleGuide() {
        guard !guideShown, privacyAgreed else { return }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 600_000_000)
            guard !guideShown else { return }
            showGuide = true
        }
    }

    /// 隐私门关上了 → 往下走（解锁 / 选模式 / 通知 / 引导）
    private func afterPrivacyGate() {
        guard privacyAgreed, launchStep == .privacy else { return }
        launchStep = .unlock
        advanceLaunch()
    }

    /// 锁开了 → 往下走（选模式 …）
    private func afterUnlock() {
        guard launchStep == .unlock else { return }
        launchStep = .mode
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 250_000_000)
            advanceLaunch()
        }
    }

    /// 选完买家 / 画师
    private func chooseMode(_ mode: AppMode) {
        appModeRaw = mode.rawValue
        modeChosen = true          // 这个一写，onChange(of: modeChosen) 会接着往下走
    }

    private func onDeadlineRemindersChanged(_ isOn: Bool) {
        if isOn { Task { await Reminders.askPermission() } }
        Reminders.reschedule(items, enabled: isOn)
    }

    private func onDataRestored(_ note: Notification) {
        items = Storage.load()
    }

    private func handleOpenURL(_ url: URL) {
        if let n = Backup.restore(from: url) {
            openNote = String(localized: "已从「\(url.lastPathComponent)」恢复 \(n) 条约稿 ✅")
        } else {
            openNote = String(localized: "这个文件读不出来 —— 可能不是约稿账本的备份。")
        }
    }

    private func onScenePhaseChanged(_ phase: ScenePhase) {
        // ⚠️ 隐私门还盖着的时候不锁、也不刷脸（2026-12-03）——
        //    开屏只该有那扇门；这里要是插一脚，刷脸界面又会压到政策上面去。
        if showPrivacyGate { return }
        if phase == .background {
            if Biometrics.inFlight { return }
            guard lockEnabled else { return }
            locked = true
            if !authenticating { shouldAutoPrompt = true }
        } else if phase == .active && locked && shouldAutoPrompt {
            shouldAutoPrompt = false
            askUnlock()
        }
    }

    // MARK: - 锁

    // ⚠️ 原来的 `lockNow()` 删掉了（2026-12-03）：开屏锁不锁、什么时候刷脸，
    //    现在全归 `advanceLaunch()` 的 `.unlock` 一步管，留着它就是第二个入口。
    //    它原本做三件事：置 `locked`、武装 `shouldAutoPrompt`、问一次刷脸 ——
    //    前两件在原地做（要一帧不差地盖上），刷脸那一下延后 400ms（等隐私门收完）。

    // 用户可能抬手取消刷脸 —— 取消之后就停在锁屏，
    // 让他自己点「用 Face ID 解锁」或「用密码解锁」再试，别自动追着弹
    private func askUnlock() {
        guard !authenticating else { return }     // 已经在弹了，别叠第二个
        authenticating = true
        Biometrics.authenticate(reason: String(localized: "解锁约稿账本")) { ok in
            authenticating = false
            // ⚠️ 「别再自动弹一轮」这个标记要**当场**清掉，不能跟着下面一起延后：
            //    系统刷脸界面收走时 App 会回到前台，而上面 onChange(scenePhase)
            //    里挂着「回到前台且还锁着 → 自动弹一次」的逻辑 ——
            //    留着这个标记不放，用户会被自己的锁屏再拦一次。
            //
            // ⚠️⚠️ **成没成都要清**（2026-10-24 逸风报的 iOS bug：
            //    「刷脸不成功点取消会二次刷脸」）。
            //    这行原来写在 `if ok` 里面 —— 抬手取消（ok = false）时它压根没执行，
            //    标记还挂着；而系统刷脸界面收走会让 scenePhase 从 .inactive 回到 .active，
            //    正好命中上面 onChange 里那条「回前台 + 还锁着 + 武装过 → 自动弹一次」
            //    → 锁屏上立刻又弹一轮，像鬼打墙。
            //    取消的正确语义是「停在锁屏，等他自己点按钮」（见 askUnlock 上方那段注释），
            //    所以这里必须无条件清掉，不能留在分支里。
            shouldAutoPrompt = false
            if ok {

                // ⚠️⚠️ **锁屏要等一下再淡出**（2026-10-12 修筱晞报的
                //    「Face ID 解锁的时候刷的一下消失」）。
                //
                //    这里本来就有 `.transition(.opacity)` + `.animation(...)`，
                //    动画是写对了的 —— 看不见的原因是**时机**：
                //
                //      这个回调是「人脸刚认出来」那一刻回来的；
                //      而系统那个刷脸界面，还要再停零点几秒才自己收走。
                //      当场就把 `locked` 置 false，那 0.25 秒的淡出是在
                //      刷脸界面**底下**演完的 —— 等界面收走、App 回到可见，
                //      动画早跑完了，人看到的就只剩结果，感觉是「刷」的一下。
                //
                //    等界面收走再淡，这一下才真看得见。
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                    withAnimation(.easeInOut(duration: 0.3)) {
                        locked = false
                    }
                }
            }
        }
    }
}
