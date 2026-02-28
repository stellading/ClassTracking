import SwiftUI

// --- 1. 数据模型 ---
struct LessonRecord: Identifiable, Codable {
    var id = UUID()
    let date: Date
}

struct TopUpRecord: Identifiable, Codable {
    var id = UUID()
    let date: Date
    let amount: Int
}

struct ContentView: View {
    @Environment(\.openURL) var openURL
    
    // --- 2. 持久化存储 ---
    @AppStorage("courseName") private var courseName: String = "课程名称"
    @AppStorage("teacherName") private var teacherName: String = "未设置老师"
    @AppStorage("classLocation") private var classLocation: String = "添加地点"
    @AppStorage("payURL") private var payURL: String = ""
    
    @AppStorage("historyCount") private var historyCount: Int = 0
    @AppStorage("remainingLessons") private var remainingLessons: Int = 0
    @AppStorage("isFirstTimeSet") private var isFirstTimeSet: Bool = false
    
    @State private var history: [LessonRecord] = []
    @State private var topUpHistory: [TopUpRecord] = []
    
    @State private var isCollapsed: Bool = true
    @State private var isTopUpCollapsed: Bool = true
    @State private var isEditingMode = false
    @State private var showTopUpAlert = false
    @State private var showBackupAlert = false
    @State private var inputAmount = ""
    @State private var selectedTab = 0
    @State private var showDeleteConfirm = false
    @State private var recordToDelete: AnyIdentifiable?
    @State private var tempHistoryInput: String = ""

    var completedLessons: Int { historyCount + history.count }
    var totalLessons: Int { completedLessons + remainingLessons }

    var body: some View {
        ZStack {
            Color(UIColor.systemGroupedBackground).ignoresSafeArea()

            // ✅ 使用 VStack 撑满屏幕，不使用外层 ScrollView
            VStack(spacing: 15) {
                headerCard
                dataGridView
                actionButtons
                
                // ✅ 核心：记录模块
                recordsSection
                
                // ✅ 自动撑开间距，把按钮挤到屏幕最底部的最后一行
                Spacer()

                // ✅ 导出按钮：永远在屏幕最后一行位置
                Button(action: copyAllDataToClipboard) {
                    Label("导出数据快照", systemImage: "doc.on.doc")
                        .font(.footnote.bold())
                        .padding(.vertical, 12)
                        .frame(maxWidth: .infinity)
                        .background(Color.white)
                        .cornerRadius(12)
                        .foregroundColor(.secondary)
                }
                .padding(.bottom, 5)
            }
            .padding()
        }
        .onAppear(perform: loadAllData)
        .alert("数据已备份", isPresented: $showBackupAlert) { Button("确定", role: .cancel) {} }
        .alert("购买新课时", isPresented: $showTopUpAlert) {
            TextField("请输入购买的节数", text: $inputAmount).keyboardType(.numberPad)
            Button("取消", role: .cancel) { inputAmount = "" }
            Button("确认") {
                if let amount = Int(inputAmount), amount > 0 {
                    self.remainingLessons += amount
                    withAnimation(.spring()) {
                        self.topUpHistory.insert(TopUpRecord(date: Date(), amount: amount), at: 0)
                    }
                    inputAmount = ""
                    saveAllData()
                }
            }
        }
        .alert("确认撤回？", isPresented: $showDeleteConfirm) {
            Button("取消", role: .cancel) { recordToDelete = nil }
            Button("确定撤回", role: .destructive) { confirmDeletion() }
        }
    }

    // --- 界面组件 ---

    var headerCard: some View {
        VStack(alignment: .leading, spacing: 15) {
            HStack {
                if isEditingMode {
                    TextField("课程名称", text: $courseName)
                        .textFieldStyle(PlainTextFieldStyle()).font(.title2.bold()).padding(8)
                        .background(Color.blue.opacity(0.1)).cornerRadius(8)
                } else {
                    Text(courseName).font(.title.bold()).foregroundColor(.primary)
                }
                Spacer()
                Button(action: {
                    if isEditingMode && !isFirstTimeSet {
                        if let val = Int(tempHistoryInput) { historyCount = val; isFirstTimeSet = true }
                    }
                    withAnimation { isEditingMode.toggle() }
                }) {
                    Image(systemName: isEditingMode ? "checkmark.circle.fill" : "ellipsis.circle.fill")
                        .font(.title2).foregroundColor(.blue)
                }
            }

            VStack(alignment: .leading, spacing: 10) {
                if isEditingMode && !isFirstTimeSet {
                    VStack(alignment: .leading, spacing: 4) {
                        Label("初始化历史课时", systemImage: "exclamationmark.shield.fill")
                            .font(.caption.bold()).foregroundColor(.orange)
                        TextField("已完成总数", text: $tempHistoryInput).keyboardType(.numberPad).textFieldStyle(RoundedBorderTextFieldStyle())
                    }
                    .padding().background(Color.orange.opacity(0.1)).cornerRadius(12)
                }

                InfoRow(icon: "person.crop.circle.fill", label: "授课老师", value: $teacherName, isEditing: isEditingMode)
                InfoRow(icon: "location.circle.fill", label: "上课地点", value: $classLocation, isEditing: isEditingMode)
                
                if !isEditingMode && !payURL.isEmpty {
                    Button(action: handleOpenURL) {
                        Label("付费网址", systemImage: "link.circle.fill").font(.subheadline.bold()).foregroundColor(.blue)
                    }
                } else if isEditingMode {
                    InfoRow(icon: "link.circle.fill", label: "付费网址", value: $payURL, isEditing: isEditingMode)
                }
            }
        }
        .padding().background(Color.white).cornerRadius(20).shadow(color: Color.black.opacity(0.05), radius: 10, x: 0, y: 5)
    }

    var dataGridView: some View {
        HStack(spacing: 15) {
            dataBox(title: "总课时", value: "\(totalLessons)", icon: "archivebox.fill", color: .gray)
            dataBox(title: "已完成", value: "\(completedLessons)", icon: "checkmark.seal.fill", color: .green)
            dataBox(title: "当前剩余", value: "\(remainingLessons)", icon: "hourglass", color: remainingLessons <= 3 ? .red : .blue)
        }
    }

    var actionButtons: some View {
        HStack(spacing: 15) {
            Button(action: {
                if remainingLessons > 0 {
                    withAnimation(.spring()) {
                        self.remainingLessons -= 1
                        self.history.insert(LessonRecord(date: Date()), at: 0)
                    }
                    saveAllData()
                }
            }) {
                VStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill").font(.system(size: 28, weight: .bold))
                    Text("完成课程").font(.headline)
                }
                .frame(maxWidth: .infinity).padding(.vertical, 20)
                .background(remainingLessons > 0 ? Color.green : Color.gray)
                .foregroundColor(.white).cornerRadius(20)
            }
            .disabled(remainingLessons <= 0)

            Button(action: { showTopUpAlert = true }) {
                VStack(spacing: 8) {
                    Image(systemName: "plus.app.fill").font(.system(size: 28, weight: .bold))
                    Text("课时续费").font(.headline)
                }
                .frame(maxWidth: .infinity).padding(.vertical, 20)
                .background(Color.blue).foregroundColor(.white).cornerRadius(20)
            }
        }
    }

    var recordsSection: some View {
        VStack(spacing: 0) {
            // 标签切换
            Picker("", selection: $selectedTab) {
                Text("上课记录").tag(0)
                Text("续费记录").tag(1)
            }
            .pickerStyle(.segmented)
            .padding(.bottom, 10)

            // ✅ 真正支持滑动的内部容器
            ScrollView(.vertical, showsIndicators: true) {
                VStack(spacing: 0) {
                    if selectedTab == 0 {
                        if history.isEmpty { emptyState } else {
                            let currentTotal = historyCount + history.count
                            let enumeratedHistory = Array(history.enumerated())
                            ForEach(enumeratedHistory, id: \.element.id) { index, record in
                                lessonRow(record: record, lessonNumber: currentTotal - index)
                                if record.id != enumeratedHistory.last?.element.id {
                                    Divider().padding(.leading, 50)
                                }
                            }
                        }
                    } else {
                        if topUpHistory.isEmpty { emptyState } else {
                            ForEach(topUpHistory) { record in
                                topUpRow(record: record)
                                if record.id != topUpHistory.last?.id {
                                    Divider().padding(.leading, 50)
                                }
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle()) // ✅ 确保点击空白处也能滑动
            }
            .background(Color.white)
            .cornerRadius(20)
            .frame(minHeight: 250, maxHeight: 350) // ✅ 关键：给一个高度范围，允许它在这个高度内滚动
        }
    }

    // --- 方法逻辑 ---

    func handleOpenURL() {
        guard !payURL.isEmpty else { return }
        var s = payURL.trimmingCharacters(in: .whitespacesAndNewlines)
        if !s.lowercased().hasPrefix("http") { s = "https://" + s }
        if let url = URL(string: s) { openURL(url) }
    }

    func copyAllDataToClipboard() {
        let export = "📊 【\(courseName)】记录备份\n授课老师：\(teacherName)\n累计完成：\(completedLessons) 节\n当前剩余：\(remainingLessons) 节\n总课时：\(totalLessons) 节"
        UIPasteboard.general.string = export
        showBackupAlert = true
    }

    func expandButton(isOpen: Bool, count: Int, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(isOpen ? "收起记录" : "展开全部记录")
                Text("(\(count)条)").font(.caption.monospacedDigit())
            }
            .font(.footnote.bold()).foregroundColor(.blue).padding(.vertical, 10)
        }
    }

    func dataBox(title: String, value: String, icon: String, color: Color) -> some View {
        VStack(spacing: 8) {
            Image(systemName: icon).foregroundColor(color).font(.subheadline)
            Text(value).font(.title3.bold()).foregroundColor(.primary)
            Text(title).font(.system(size: 10)).foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 15).background(Color.white).cornerRadius(15)
    }

    func lessonRow(record: LessonRecord, lessonNumber: Int) -> some View {
        HStack(spacing: 15) {
            Image(systemName: "checkmark.circle.fill").foregroundColor(.green).font(.title3)
            VStack(alignment: .leading) {
                Text("第 \(lessonNumber) 节课").font(.subheadline.bold())
                Text(formatDate(record.date)).font(.caption).foregroundColor(.secondary)
            }
            Spacer()
            Button(action: { recordToDelete = AnyIdentifiable(value: record); showDeleteConfirm = true }) {
                Image(systemName: "arrow.uturn.left").font(.footnote).foregroundColor(.gray)
            }
        }
        .padding()
    }

    func topUpRow(record: TopUpRecord) -> some View {
        HStack(spacing: 15) {
            Image(systemName: "plus.circle.fill").foregroundColor(.blue).font(.title3)
            VStack(alignment: .leading) {
                Text("续费课时").font(.subheadline.bold())
                Text(formatDate(record.date)).font(.caption).foregroundColor(.secondary)
            }
            Spacer()
            Text("+\(record.amount)").font(.subheadline.bold()).foregroundColor(.blue)
            Button(action: { recordToDelete = AnyIdentifiable(value: record); showDeleteConfirm = true }) {
                Image(systemName: "trash").font(.footnote).foregroundColor(.red.opacity(0.6))
            }
        }
        .padding()
    }

    var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: "tray").font(.largeTitle).foregroundColor(.gray.opacity(0.3))
            Text("暂无记录").font(.footnote).foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity).padding(40)
    }

    func confirmDeletion() {
        if let record = recordToDelete?.value as? LessonRecord {
            withAnimation { self.remainingLessons += 1; if let index = history.firstIndex(where: { $0.id == record.id }) { history.remove(at: index) } }
        } else if let record = recordToDelete?.value as? TopUpRecord {
            withAnimation { self.remainingLessons = max(0, remainingLessons - record.amount); if let index = topUpHistory.firstIndex(where: { $0.id == record.id }) { topUpHistory.remove(at: index) } }
        }
        saveAllData(); recordToDelete = nil
    }

    func saveAllData() {
        if let encodedH = try? JSONEncoder().encode(history) { UserDefaults.standard.set(encodedH, forKey: "lesson_history") }
        if let encodedT = try? JSONEncoder().encode(topUpHistory) { UserDefaults.standard.set(encodedT, forKey: "topup_history") }
    }
    
    func loadAllData() {
        if let dataH = UserDefaults.standard.data(forKey: "lesson_history"), let decodedH = try? JSONDecoder().decode([LessonRecord].self, from: dataH) { history = decodedH }
        if let dataT = UserDefaults.standard.data(forKey: "topup_history"), let decodedT = try? JSONDecoder().decode([TopUpRecord].self, from: dataT) { topUpHistory = decodedT }
    }
    func formatDate(_ date: Date) -> String { let f = DateFormatter(); f.dateFormat = "YYYY年MM月dd日 HH:mm"; return f.string(from: date) }
}

struct InfoRow: View {
    let icon: String
    let label: String
    @Binding var value: String
    var isEditing: Bool

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon).foregroundColor(.secondary).frame(width: 20)
            if isEditing {
                TextField(label, text: $value).textFieldStyle(RoundedBorderTextFieldStyle()).font(.subheadline)
            } else {
                Text("\(label): \(value.isEmpty ? "未设置" : value)").font(.subheadline).foregroundColor(.secondary)
            }
        }
    }
}

struct AnyIdentifiable: Identifiable { let id = UUID(); let value: Any }

// --- 3. 预览部分 ---
struct ContentView_Previews: PreviewProvider {
    static var previews: some View {
        ContentView()
    }
}

