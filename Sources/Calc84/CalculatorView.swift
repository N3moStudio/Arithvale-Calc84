#if os(iOS)
import SwiftUI
import UIKit
import UniformTypeIdentifiers
import CalcCore

enum CalcTheme {
    static var accent: Color { Calc84Palette.color(.accent) }
    static var display: Color { Calc84Palette.color(.surface) }
}

private struct CalculationRecord: Identifiable {
    let id = UUID()
    let expression: String
    let result: String
    let degrees: Bool
    let scientific: Bool
}

struct CalculatorView: View {
    @EnvironmentObject private var vault: VaultModel
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var textSize
    @ScaledMetric(relativeTo: .largeTitle) private var scaledDisplaySize: CGFloat = 52
    private var displaySize: CGFloat {
        // Preserve the original caret metrics at accessibility sizes.
        textSize.isAccessibilitySize ? scaledDisplaySize : scaledDisplaySize * Calc84Layout.displayScale
    }
    @AppStorage("calculatorGlassTint") private var glassTintValue = GlassTint.plum.rawValue
    @Environment(\.calc84Theme) private var theme
    @State private var expression = ""
    @State private var entrySelection: NSRange?
    @State private var result = "0"
    @State private var degrees = true
    @State private var scientific = false
    @State private var didEvaluate = false
    @State private var calculationError: String?
    // Editing a computed/history value must never turn it into an access code.
    @State private var directCodeEntry = true
    @State private var access = false
    @State private var dismissingForBackground = false
    @State private var unlockInFlight = false
    @State private var showingHistory = false
    @State private var confirmingClear = false
    @State private var copyNotice: UUID?
    @State private var showingSettings = false
    @State private var history: [CalculationRecord] = []
    private var ink: Color { Calc84Palette.color(.text, theme: theme) }
    private var glassTint: GlassTint { GlassTint(rawValue: glassTintValue) ?? .plum }
    private var displayValue: String { calculationError ?? (didEvaluate || expression.isEmpty ? result : expression) }
    private var isEditingEntry: Bool { !didEvaluate && calculationError == nil && !expression.isEmpty }
    private var selection: NSRange {
        let length = expression.utf16.count
        if let entrySelection, (0...length).contains(entrySelection.location),
           (0...(length - entrySelection.location)).contains(entrySelection.length) {
            return entrySelection
        }
        return NSRange(location: length, length: 0)
    }

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            Group {
                if size.width >= 540, size.height >= 268, size.width > size.height * 1.25 {
                    wideCalculator(size)
                } else {
                    uprightCalculator(size)
                }
            }.background { Calc84Palette.color(.canvas, theme: theme).ignoresSafeArea() }
        }
            .sheet(isPresented: $showingSettings) {
                NavigationStack {
                    ThemedForm {
                        Section { AppearanceSettingsCard() }
                        Section("Calculator") {
                            Toggle("Scientific buttons", isOn: $scientific)
                            Toggle("Use degrees", isOn: $degrees)
                        }
                        Section { LabeledContent(AppBrand.name, value: AppBrand.version) }
                    }.contentMargins(.top, 16, for: .scrollContent)
                        .navigationTitle("Calculator Settings").navigationBarTitleDisplayMode(.inline)
                        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { showingSettings = false } } }
                }.tint(Calc84Palette.color(.accent, theme: theme))
            }
            .sheet(isPresented: $showingHistory) {
                NavigationStack {
                    ThemedList {
                        if history.isEmpty {
                            ContentUnavailableView("No Calculations", systemImage: "clock.arrow.circlepath",
                                                   description: Text("Tap equals to save a result here. History clears when you leave the app."))
                        } else {
                            Text("Tap a result to use it. Touch and hold to edit the calculation.")
                                .font(.footnote).foregroundStyle(Calc84Palette.color(.muted, theme: theme))
                        }
                        ForEach(history) { item in
                            historyRow(item)
                        }
                    }.navigationTitle("History").navigationBarTitleDisplayMode(.inline)
                        .alert("Clear History?", isPresented: $confirmingClear) {
                            Button("Clear History", role: .destructive) { history.removeAll(); copyNotice = nil }
                            Button("Cancel", role: .cancel) {}
                        } message: { Text("Your current calculation will stay on the display.") }
                        .safeAreaInset(edge: .bottom) {
                            if copyNotice != nil {
                                Label("Result copied", systemImage: "checkmark.circle.fill")
                                    .font(.subheadline.weight(.semibold))
                                    .padding(.horizontal, 16).padding(.vertical, 10)
                                    .background(.regularMaterial, in: Capsule())
                                    .accessibilityHidden(true)
                            }
                        }
                        .task(id: copyNotice) {
                            guard let notice = copyNotice else { return }
                            try? await Task.sleep(for: .seconds(2))
                            if !Task.isCancelled, copyNotice == notice { copyNotice = nil }
                        }
                        .onDisappear { confirmingClear = false; copyNotice = nil }
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) { Button("Clear", role: .destructive) { confirmingClear = true }.disabled(history.isEmpty) }
                            ToolbarItem(placement: .confirmationAction) { Button("Done") { showingHistory = false } }
                        }
                }
            }
            .fullScreenCover(isPresented: $access, onDismiss: {
                if !dismissingForBackground { vault.lock() }
                dismissingForBackground = false
            }) {
                // PrivateSpaceView also closes in response to the model locking.
                // That notification is a dismissal, not a second explicit Lock.
                PrivateSpaceView { access = false }.environmentObject(vault)
            }
            .alert("Couldn’t Complete", isPresented: Binding(get: { !access && vault.message != nil }, set: { if !$0 { vault.message = nil } })) {
                Button("Close", role: .cancel) { vault.message = nil }
            } message: { Text(vault.message ?? "") }
            .onChange(of: scenePhase) { _, phase in
                if phase == .background {
                    if access { dismissingForBackground = true }
                    vault.lock(forBackground: true); access = false; showingHistory = false; showingSettings = false
                    expression = ""; result = "0"; didEvaluate = false; directCodeEntry = true; calculationError = nil; history = []
                    entrySelection = nil
                }
            }
    }

    @ViewBuilder private var calculatorToolbar: some View {
        HStack(spacing: 8) {
            toolbarButton("History", symbol: "clock.arrow.circlepath") { showingHistory = true }
            Spacer(minLength: 2)
            if !textSize.isAccessibilitySize { calculatorTitle }
            Spacer(minLength: 2)
            Menu {
                Button(scientific ? "Basic Calculator" : "Scientific Calculator") { scientific.toggle() }
                Button(degrees ? "Use Radians" : "Use Degrees") { degrees.toggle() }
            } label: {
                Image(systemName: "plus.forwardslash.minus").frame(width: 44, height: 44)
                    .dynamicTypeSize(.xSmall ... .xxxLarge)
                    .modifier(Calc84Glass(tint: glassTint, shape: Circle()))
            }.accessibilityLabel("Calculator mode")
            toolbarButton("Settings", symbol: "gearshape") { showingSettings = true }
        }.font(.title3.weight(.medium)).padding(.top, 6)
        if textSize.isAccessibilitySize { calculatorTitle.padding(.top, 8) }
    }

    @ViewBuilder private var scientificKeys: some View {
        if scientific {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 7), count: 4), spacing: 7) {
                ForEach(["sin", "cos", "tan", "sqrt", "ln", "log", "π", "^", "(", ")", "e", degrees ? "DEG" : "RAD"], id: \.self) { key in
                    Button {
                        if key == "DEG" || key == "RAD" { degrees.toggle() } else { press(key) }
                    } label: {
                        Text(key == "sqrt" ? "√" : key).font(.headline)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .contentShape(Rectangle())
                    }.modifier(Calc84Glass(tint: glassTint, shape: Capsule()))
                }
            }.buttonStyle(CalcKeyStyle()).padding(.bottom, 8)
        }
    }

    private func numberPad(side: CGFloat) -> some View {
        let keyHeight = min(side, Calc84Layout.keyHeightLimit)
        return VStack(spacing: 7) {
            HStack(spacing: 7) {
                HStack(spacing: 0) {
                    Button { press("⌫") } label: {
                        Image(systemName: "delete.left").font(.system(size: min(26, side * 0.34)))
                            .frame(width: side, height: keyHeight)
                    }.accessibilityLabel(entrySelection == nil ? "Delete last character" : "Delete at caret")
                    Rectangle().fill(ink.opacity(0.22))
                        .frame(width: 1, height: keyHeight * 0.42)
                        .allowsHitTesting(false).accessibilityHidden(true)
                    Button { press("AC") } label: {
                        Text("AC").font(.system(size: min(27, side * 0.34), design: .rounded))
                            .frame(width: side + 6, height: keyHeight)
                    }.accessibilityLabel("Clear all")
                }.modifier(Calc84Glass(tint: glassTint, shape: Calc84Layout.keyShape(height: keyHeight), interactive: false))
                    .contextMenu { Button("Clear Current Entry") { press("C") } }
                key("%", side: side, utility: true)
                key("÷", side: side)
            }
            ForEach([["7", "8", "9", "×"], ["4", "5", "6", "−"], ["1", "2", "3", "+"], ["+/−", "0", ".", "="]], id: \.self) { row in
                HStack(spacing: 7) { ForEach(row, id: \.self) { value in key(value, side: side) } }
            }
        }.buttonStyle(CalcKeyStyle()).padding(.bottom, 10)
    }

    private func uprightCalculator(_ size: CGSize) -> some View {
        let width = max(197, min(size.width - 36, 390))
        let side = max(44, min((width - 21) / 4, (size.height - 226) / 5))
        let panel = Calc84GlassGroup {
            VStack(spacing: 0) {
                calculatorToolbar
                Spacer(minLength: 16)
                calculatorDisplay(width: width - 2 * Calc84Layout.displayInset)
                scientificKeys
                numberPad(side: side)
            }.foregroundStyle(ink).frame(width: width)
                .frame(minHeight: size.height, alignment: .bottom).frame(maxWidth: .infinity)
        }
        return ViewThatFits(in: .vertical) {
            panel.fixedSize(horizontal: false, vertical: true)
            ScrollView { panel }
        }
    }

    private func wideCalculator(_ size: CGSize) -> some View {
        // Reserve the full five rows, including four 7-point gaps and the bottom inset.
        // Only the display column may need extra height for large type or scientific keys.
        let side = max(44, min(88, floor((size.height - 42) / 5), floor((size.width - 306) / 4)))
        let padWidth = side * 4 + 21
        let columnWidth = min(390, size.width - padWidth - 56)
        return Calc84GlassGroup {
            HStack(spacing: 24) {
                ScrollView {
                    VStack(spacing: 0) {
                        calculatorToolbar
                        Spacer(minLength: 12)
                        calculatorDisplay(width: columnWidth - 2 * Calc84Layout.displayInset)
                        scientificKeys
                    }
                    .frame(width: columnWidth)
                    .frame(minHeight: size.height)
                }
                .frame(width: columnWidth, height: size.height)
                .scrollBounceBehavior(.basedOnSize)
                numberPad(side: side).frame(width: padWidth)
            }
            .foregroundStyle(ink)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func historyRow(_ item: CalculationRecord) -> some View {
        HStack(spacing: 12) {
            Button {
                expression = item.result; result = item.result; didEvaluate = true
                entrySelection = nil; directCodeEntry = false; calculationError = nil; showingHistory = false
            } label: {
                VStack(alignment: .trailing, spacing: 6) {
                    Text(item.expression).font(.subheadline).foregroundStyle(Calc84Palette.color(.muted, theme: theme))
                    Text(item.result).font(.title2).foregroundStyle(Calc84Palette.color(.text, theme: theme))
                }.multilineTextAlignment(.trailing)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .trailing)
                    .contentShape(Rectangle())
            }
            .accessibilityHint("Uses this result in the calculator.")
            .contextMenu {
                Button("Edit Expression", systemImage: "pencil") { editHistoryExpression(item) }
                Button("Copy Result", systemImage: "document.on.document") { copyHistoryResult(item.result) }
            }
            .accessibilityAction(named: Text("Edit Expression")) { editHistoryExpression(item) }
            .accessibilityAction(named: Text("Copy Result")) { copyHistoryResult(item.result) }

            Button { copyHistoryResult(item.result) } label: {
                Image(systemName: "doc.on.doc")
                    .font(.body.weight(.medium))
                    .foregroundStyle(Calc84Palette.color(.text, theme: theme))
                    .frame(width: 44, height: 44)
                    .background(Calc84Palette.color(.accent, theme: theme).opacity(0.12), in: Circle())
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Copy answer")
            .accessibilityValue(Text(verbatim: item.result))
            .accessibilityHint("Keeps your current calculation in place.")
            .accessibilityIdentifier("history.copy")
        }
        .buttonStyle(.borderless)
    }

    private func editHistoryExpression(_ item: CalculationRecord) {
        expression = item.expression
        result = item.result
        degrees = item.degrees
        scientific = item.scientific
        didEvaluate = false
        directCodeEntry = false
        calculationError = nil
        entrySelection = NSRange(location: expression.utf16.count, length: 0)
        showingHistory = false
    }

    private func copyHistoryResult(_ value: String) {
        UIPasteboard.general.setItems([[UTType.utf8PlainText.identifier: value]], options: [.localOnly: true])
        copyNotice = UUID()
        UIAccessibility.post(notification: .announcement, argument: String(localized: "Result copied"))
    }

    private func calculatorDisplay(width: CGFloat) -> some View {
        VStack(alignment: .trailing, spacing: 6) {
            let previous = (didEvaluate || calculationError != nil) && expression != displayValue ? expression : ""
            if !previous.isEmpty {
                ScrollView(.horizontal) {
                    Text(previous).font(.title3).monospacedDigit().fixedSize()
                        .foregroundStyle(Calc84Palette.color(.muted, theme: theme))
                        .frame(minWidth: width, alignment: .trailing)
                }.defaultScrollAnchor(.trailing).fixedSize(horizontal: false, vertical: true)
            } else {
                Text(" ").font(.title3).accessibilityHidden(true)
            }
            primaryDisplay(width: width)
        }.frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.horizontal, Calc84Layout.displayInset)
            .padding(.vertical, Calc84Layout.displayPadding)
            .background(Calc84Layout.displayBackground(theme: theme), in: RoundedRectangle(cornerRadius: 24))
            .padding(.bottom, 18)
    }

    private func primaryDisplay(width: CGFloat) -> some View {
        Group {
            if let calculationError {
                Label(calculationError, systemImage: "exclamationmark.circle.fill")
                    .font(.title2.weight(.semibold)).multilineTextAlignment(.trailing)
                    .foregroundStyle(Calc84Palette.warning(theme: theme))
                    .fixedSize(horizontal: false, vertical: true)
            } else if isEditingEntry {
                let largeFont = entryFont(size: displaySize)
                let largeWidth = (expression as NSString).size(withAttributes: [.font: largeFont]).width
                let font = largeWidth + 2 <= width ? largeFont : entryFont(size: scaledDisplaySize * 34 / 52)
                CalculatorEntryView(expression: expression, width: width, font: font, ink: UIColor(ink), range: selection,
                                    selection: $entrySelection)
                    .frame(width: width, height: ceil(font.lineHeight) + 2)
            } else {
                ViewThatFits(in: .horizontal) {
                    Text(displayValue).font(.system(size: displaySize, design: .rounded)).fixedSize()
                    ScrollViewReader { reader in
                        ScrollView(.horizontal) {
                            HStack(spacing: 0) {
                                Text(displayValue).font(.system(size: scaledDisplaySize * 34 / 52, design: .rounded)).fixedSize()
                                Color.clear.frame(width: 1).id("resultEnd")
                            }
                        }.defaultScrollAnchor(.trailing)
                            .onChange(of: displayValue) { _, _ in reader.scrollTo("resultEnd", anchor: .trailing) }
                    }.fixedSize(horizontal: false, vertical: true)
                }.monospacedDigit()
            }
        }.accessibilityElement(children: .ignore)
            .accessibilityLabel("Calculator display")
            .accessibilityValue(displayValue)
            .accessibilityActions {
                if isEditingEntry {
                    Button("Move caret left") { moveCaret(forward: false) }
                    Button("Move caret right") { moveCaret(forward: true) }
                }
            }
    }

    private func entryFont(size: CGFloat) -> UIFont {
        let font = UIFont.monospacedDigitSystemFont(ofSize: size, weight: .regular)
        return UIFont(descriptor: font.fontDescriptor.withDesign(.rounded) ?? font.fontDescriptor, size: size)
    }

    private func moveCaret(forward: Bool) {
        let text = expression as NSString
        let range = selection
        let edge = forward ? NSMaxRange(range) : range.location
        let offset: Int
        if range.length > 0 || (forward ? edge == text.length : edge == 0) {
            offset = edge
        } else {
            let character = text.rangeOfComposedCharacterSequence(at: forward ? edge : edge - 1)
            offset = forward ? NSMaxRange(character) : character.location
        }
        entrySelection = NSRange(location: offset, length: 0)
        if offset == 0 {
            UIAccessibility.post(notification: .announcement, argument: "Start of expression")
        } else {
            let previous = text.rangeOfComposedCharacterSequence(at: offset - 1)
            UIAccessibility.post(notification: .announcement, argument: "After \(text.substring(with: previous)), position \(offset) of \(text.length)")
        }
    }

    private func replaceEntry(_ range: NSRange, with replacement: String) {
        expression = (expression as NSString).replacingCharacters(in: range, with: replacement)
        if entrySelection != nil {
            entrySelection = expression.isEmpty ? nil : NSRange(location: range.location + replacement.utf16.count, length: 0)
        }
    }

    private func toolbarButton(_ title: LocalizedStringKey, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).frame(width: 44, height: 44).contentShape(Rectangle())
                .dynamicTypeSize(.xSmall ... .xxxLarge)
        }.accessibilityLabel(title)
            .modifier(Calc84Glass(tint: glassTint, shape: Circle()))
    }
    private var calculatorTitle: some View {
        Text(AppBrand.name).font(.headline.weight(.semibold))
            .foregroundStyle(ink)
            .fixedSize(horizontal: false, vertical: true)
    }
    @ViewBuilder private func key(_ value: String, side: CGFloat, utility: Bool = false) -> some View {
        if value == "=" {
            if #available(iOS 26.0, *) {
                modernEquals(side: side)
            } else {
                // SwiftUI on iOS 17 can consume the tap when a high-priority hold fails.
                // Keep the same appearance and give the native button both actions.
                let height = min(side, Calc84Layout.keyHeightLimit)
                CalculatorEqualsButton(evaluate: { press("=") }, hold: unlockLibrary)
                    .frame(width: side, height: height)
                    .background(Calc84Palette.color(.accent, theme: theme), in: Calc84Layout.keyShape(height: height))
                    .overlay {
                        Text("=")
                            .font(.system(size: min(30, side * 0.38), weight: .semibold, design: .rounded))
                            .foregroundStyle(Calc84Palette.color(.onAccent, theme: theme))
                            .allowsHitTesting(false).accessibilityHidden(true)
                    }
            }
        } else { keyFace(value, side: side, utility: utility) }
    }

    private func modernEquals(side: CGFloat) -> some View {
        keyFace("=", side: side, utility: false)
            // Recognize at the threshold while still held; a short tap remains Equals.
            .highPriorityGesture(LongPressGesture(minimumDuration: 0.5, maximumDistance: 10)
                .onEnded { _ in unlockLibrary() })
            .accessibilityAction(named: "Hold Equals") { unlockLibrary() }
    }
    private func keyFace(_ value: String, side: CGFloat, utility: Bool) -> some View {
        let operation = ["÷", "×", "−", "+", "="].contains(value)
        let height = min(side, Calc84Layout.keyHeightLimit)
        let shape = Calc84Layout.keyShape(height: height)
        let solid = value == "=" || (operation && (reduceTransparency || contrast == .increased))
        return Button { press(value) } label: {
            let face = Text(value)
                .font(.system(size: min(30, side * 0.38), weight: operation ? .semibold : .regular, design: .rounded))
                .frame(width: side, height: height)
                .foregroundStyle(Calc84Palette.color(solid ? .onAccent : operation ? .accent : .text, theme: theme))
            if solid {
                face.background(Calc84Palette.color(.accent, theme: theme), in: shape)
            } else {
                face.modifier(Calc84Glass(tint: glassTint, shape: shape))
                    .overlay(shape.strokeBorder(Calc84Palette.color(.accent, theme: theme)
                        .opacity(operation ? 0.32 : 0), lineWidth: 1).allowsHitTesting(false))
            }
        }.accessibilityLabel(label(for: value))
    }
    private func unlockLibrary() {
        guard directCodeEntry, VaultCode.isDirectEntry(expression, evaluated: didEvaluate),
              scenePhase == .active, !access, !unlockInFlight, !vault.busy else { return }
        let code = expression
        unlockInFlight = true
        Task {
            defer { unlockInFlight = false }
            if await vault.enter(code: code) {
                guard expression == code, directCodeEntry, !didEvaluate, scenePhase == .active else {
                    vault.lock(forBackground: scenePhase == .background); return
                }
                expression = ""; result = "0"; didEvaluate = false; directCodeEntry = true; calculationError = nil
                entrySelection = nil
                // Authentication stays unchanged; only the successful reveal skips the modal slide.
                var reveal = Transaction(animation: nil)
                reveal.disablesAnimations = true
                withTransaction(reveal) { access = true }
            }
        }
    }
    private func press(_ value: String) {
        calculationError = nil
        switch value {
        case "AC":
            expression = ""; result = "0"; didEvaluate = false; directCodeEntry = true; entrySelection = nil
        case "C":
            expression = Calculator.clearEntry(expression)
            result = "0"; didEvaluate = false; entrySelection = nil
            if expression.isEmpty { directCodeEntry = true }
        case "⌫":
            let range = selection
            if range.length > 0 {
                replaceEntry(range, with: "")
            } else if range.location > 0 {
                let previous = (expression as NSString).rangeOfComposedCharacterSequence(at: range.location - 1)
                replaceEntry(previous, with: "")
            }
            didEvaluate = false
            if expression.isEmpty {
                result = "0"
                directCodeEntry = true
            }
        case "2nd": scientific.toggle()
        case "=":
            directCodeEntry = false
            do {
                result = Calculator.display(try Calculator.evaluate(expression, degrees: degrees))
                if !VaultCode.isDirectEntry(expression, evaluated: false) {
                    let record = CalculationRecord(expression: expression, result: result, degrees: degrees, scientific: scientific)
                    history.insert(record, at: 0)
                    history = Array(history.prefix(30))
                }
                didEvaluate = true; entrySelection = nil
            }
            catch {
                calculationError = error.localizedDescription; didEvaluate = false
                UIAccessibility.post(notification: .announcement, argument: error.localizedDescription)
            }
        case "+/−":
            guard !expression.isEmpty, expression.count < 252 else { return }
            directCodeEntry = false
            expression = Calculator.toggleSign(didEvaluate ? result : expression); didEvaluate = false; entrySelection = nil
        default:
            guard expression.count < 248 else { return }
            if didEvaluate {
                let continuesResult = ["+", "−", "×", "÷", "^", "%"].contains(value)
                expression = continuesResult ? result : ""
                directCodeEntry = !continuesResult
                didEvaluate = false
            }
            directCodeEntry = directCodeEntry && value.count == 1 && "0123456789".contains(value)
            let token = ["sin", "cos", "tan", "sqrt", "ln", "log"].contains(value) ? value + "(" : value
            replaceEntry(selection, with: token)
        }
    }

    private func label(for key: String) -> String {
        ["2nd": "Scientific functions", "⌫": "Delete last character", "AC": "Clear all", "C": "Clear current entry", "+/−": "Change sign",
         "÷": "Divide", "×": "Multiply", "−": "Subtract", "+": "Add", "=": "Equals",
         "^": "Power", "sqrt": "Square root", "π": "Pi", "%": "Percent" ][key] ?? key
    }
}

// A recognized long press cancels the button tracking before it can send touchUpInside.
// A short tap follows UIButton's ordinary activation path, including VoiceOver.
private struct CalculatorEqualsButton: UIViewRepresentable {
    let evaluate: () -> Void
    let hold: () -> Void

    final class Key: UIButton {
        var evaluate: (() -> Void)?
        var hold: (() -> Void)?
        override var isHighlighted: Bool {
            didSet { backgroundColor = isHighlighted ? UIColor.black.withAlphaComponent(0.16) : .clear }
        }
        override func layoutSubviews() {
            super.layoutSubviews()
            layer.cornerRadius = min(bounds.width, bounds.height) / 2
        }
        @objc func calculate() { evaluate?() }
        @objc func longPress(_ gesture: UILongPressGestureRecognizer) {
            guard gesture.state == .began else { return }
            cancelTracking(with: nil)
            hold?()
        }
    }

    func makeUIView(context: Context) -> Key {
        let key = Key(frame: .zero)
        key.isAccessibilityElement = true
        key.accessibilityIdentifier = "Equals"
        key.accessibilityLabel = String(localized: "Equals")
        key.accessibilityCustomActions = [
            UIAccessibilityCustomAction(name: String(localized: "Hold Equals")) { [weak key] _ in
                guard let action = key?.hold else { return false }
                action()
                return true
            }
        ]
        key.addTarget(key, action: #selector(Key.calculate), for: .touchUpInside)
        let recognizer = UILongPressGestureRecognizer(target: key, action: #selector(Key.longPress(_:)))
        recognizer.minimumPressDuration = 0.5
        recognizer.allowableMovement = 10
        recognizer.cancelsTouchesInView = true
        key.addGestureRecognizer(recognizer)
        return key
    }

    func updateUIView(_ key: Key, context: Context) {
        key.evaluate = evaluate
        key.hold = hold
    }
}

private struct CalculatorEntryView: UIViewRepresentable {
    let expression: String
    let width: CGFloat
    let font: UIFont
    let ink: UIColor
    let range: NSRange
    @Binding var selection: NSRange?

    func makeCoordinator() -> Coordinator { Coordinator(selection: $selection) }

    func makeUIView(context: Context) -> EntryTextView {
        let view = EntryTextView(usingTextLayoutManager: false)
        view.delegate = context.coordinator
        let caretTap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.placeCaret(_:)))
        caretTap.cancelsTouchesInView = false
        caretTap.delegate = context.coordinator
        // Keep the single-tap correction from collapsing UIKit's double-tap selection.
        let numberTap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.selectNumber(_:)))
        numberTap.numberOfTapsRequired = 2
        numberTap.cancelsTouchesInView = false
        numberTap.delegate = context.coordinator
        caretTap.require(toFail: numberTap)
        view.addGestureRecognizer(numberTap)
        view.addGestureRecognizer(caretTap)
        view.inputView = UIView(frame: .zero)
        if let drop = view.textDropInteraction { view.removeInteraction(drop) }
        view.textDragInteraction?.isEnabled = false
        view.backgroundColor = .clear
        view.textAlignment = .right
        view.textContainerInset = .zero
        view.textContainer.lineFragmentPadding = 0
        view.textContainer.widthTracksTextView = false
        view.contentInsetAdjustmentBehavior = .never
        view.showsVerticalScrollIndicator = false
        view.isDirectionalLockEnabled = true
        return view
    }

    func updateUIView(_ view: EntryTextView, context: Context) {
        let coordinator = context.coordinator
        coordinator.selection = $selection
        coordinator.isUpdating = true
        defer { coordinator.isUpdating = false }

        let fontChanged = view.font != font
        if fontChanged { view.font = font }
        if view.textColor != ink {
            view.textColor = ink
            view.tintColor = ink
        }
        let textWidth = (expression as NSString).size(withAttributes: [.font: font]).width
        let containerSize = CGSize(width: max(width, ceil(textWidth) + 2), height: .greatestFiniteMagnitude)
        let sizeChanged = view.textContainer.size != containerSize
        if sizeChanged { view.textContainer.size = containerSize }

        let textChanged = view.text != expression
        if textChanged { view.text = expression }
        let selectionChanged = view.selectedRange != range
        if selectionChanged { view.selectedRange = range }
        if selection != nil, !view.isFirstResponder {
            view.becomeFirstResponder()
            view.selectedRange = range
        }
        if textChanged || selectionChanged || sizeChanged || fontChanged {
            view.layoutManager.ensureLayout(for: view.textContainer)
            view.scrollRangeToVisible(range)
        }
    }

    final class EntryTextView: UITextView {
        override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
            (action == #selector(select(_:)) || action == #selector(selectAll(_:))) &&
                super.canPerformAction(action, withSender: sender)
        }
    }

    final class Coordinator: NSObject, UITextViewDelegate, UIGestureRecognizerDelegate {
        var selection: Binding<NSRange?>
        var isUpdating = false

        init(selection: Binding<NSRange?>) { self.selection = selection }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool { true }

        @objc func selectNumber(_ tap: UITapGestureRecognizer) {
            guard let view = tap.view as? UITextView, let original = view.text,
                  !original.isEmpty, original.utf8.allSatisfy({ (48...57).contains($0) }),
                  let glyphs = view.textRange(from: view.beginningOfDocument, to: view.endOfDocument),
                  view.firstRect(for: glyphs).insetBy(dx: -4, dy: -4).contains(tap.location(in: view)) else { return }
            // A plain digit run has one unambiguous selection. Keep UIKit's normal
            // word selection for expressions, punctuation, and long presses.
            DispatchQueue.main.async { [weak self, weak view] in
                guard let self, let view, view.window != nil, view.text == original else { return }
                let range = NSRange(location: 0, length: original.utf16.count)
                view.becomeFirstResponder()
                if view.selectedRange != range { view.selectedRange = range }
                self.selection.wrappedValue = range
            }
        }

        @objc func placeCaret(_ tap: UITapGestureRecognizer) {
            guard let view = tap.view as? UITextView,
                  let position = view.closestPosition(to: tap.location(in: view)) else { return }
            let range = NSRange(location: view.offset(from: view.beginningOfDocument, to: position), length: 0)
            let original = view.text
            // Apply after UIKit's word-level first-tap placement. Double-tap and long-press
            // selection still use the native text interactions.
            DispatchQueue.main.async { [weak self, weak view] in
                guard let self, let view, view.window != nil, view.text == original,
                      view.selectedRange.length == 0 else { return }
                view.becomeFirstResponder()
                view.selectedRange = range
                self.selection.wrappedValue = range
                view.scrollRangeToVisible(range)
            }
        }

        func textViewDidChangeSelection(_ textView: UITextView) {
            guard !isUpdating, textView.isFirstResponder else { return }
            let range = textView.selectedRange
            guard Range(range, in: textView.text) != nil else { return }
            selection.wrappedValue = range
        }

        func textView(_ textView: UITextView, shouldChangeTextIn range: NSRange, replacementText text: String) -> Bool {
            // All mutations go through the calculator keypad and its direct-entry checks.
            false
        }
    }
}

struct CalcKeyStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.65 : 1)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .animation(reduceMotion ? nil : .spring(response: 0.22, dampingFraction: 1), value: configuration.isPressed)
            .contentShape(Rectangle())
    }
}
#endif
