// The settings window.
//
// Numbers that can only be judged by watching them move: how much of the box the
// pointer reveal takes, how far that reveal reaches, and how far ⌥ can scroll
// back. Every control applies to the running overlay on the same edit and writes
// through to UserDefaults as it goes — there is no OK button, because the
// overlay sitting in front of you is the preview.
//
// The on/off switches for the overlay's features stay in the menu, where they
// are one click away; this window is for the dials behind them. The recogniser's
// two switches, skipping non-speech and breaking on a speaker change, live only
// here, under Models: each one reloads the engine, which is not a thing to flip
// from a menu while watching.

import AppKit
import CaptionCore

final class SettingsWindow: NSObject, NSWindowDelegate {
    static let shared = SettingsWindow()

    // Wired up by main.swift. Getters as well as setters: the window is rebuilt
    // on every open, so it reads the live values rather than remembering any.
    var revealOpacity: () -> CGFloat = { 1 }
    var onRevealOpacity: ((CGFloat) -> Void)?
    var revealSize: () -> NSSize = { SubtitleView.defaultMaskSize }
    var onRevealSize: ((NSSize) -> Void)?
    var historyDepth: () -> Int = { OverlayController.defaultHistoryDepth }
    var onHistoryDepth: ((Int) -> Void)?
    var historyTextOpacity: () -> CGFloat = { HistoryPillView.defaultTextOpacity }
    var onHistoryTextOpacity: ((CGFloat) -> Void)?
    /// See `StackLayout.Alignment`.
    var historyAlignment: () -> StackLayout.Alignment = { .start }
    var onHistoryAlignment: ((StackLayout.Alignment) -> Void)?
    /// Seconds of no new text before the stack is forgotten, and whether that
    /// happens at all.
    var historyExpiry: () -> Double = { OverlayController.defaultHistoryExpiry }
    var onHistoryExpiry: ((Double) -> Void)?
    var historyExpires: () -> Bool = { true }
    var onHistoryExpires: ((Bool) -> Void)?
    var maxLines: () -> Int = { SubtitleView.defaultMaxLines }
    /// See `Pill.IconStyle`.
    var iconStyle: () -> Pill.IconStyle = { .header }
    /// See `Pill.TextAlignment`.
    var textAlignment: () -> Pill.TextAlignment = { .start }
    /// See `Pill.Theme`.
    var theme: () -> Pill.Theme = { .auto }
    var onMaxLines: ((Int) -> Void)?
    var boxOpacity: () -> CGFloat = { SubtitleView.defaultBackgroundOpacity }
    var onBoxOpacity: ((CGFloat) -> Void)?
    /// How far the picture behind the box is softened, in points.
    var backdropBlur: () -> CGFloat = { Pill.backdropBlur }
    var onBackdropBlur: ((CGFloat) -> Void)?
    /// Seconds with no new words before the box fades.
    var hideAfter: () -> Double = { OverlayController.defaultTextIdleTimeout }
    var onHideAfter: ((Double) -> Void)?
    /// Read-only here — text size is a menu setting. The preview needs it to
    /// draw the box the size it actually is.
    var fontSize: () -> CGFloat = { 30 }
    /// Cache folders that must not be removed — the models actually in use.
    var modelsInUse: () -> Set<String> = { [] }
    /// The same state as the menu's "Fade Away Under Pointer".
    var revealEnabled: () -> Bool = { true }
    var onToggleReveal: ((Bool) -> Void)?
    /// The same state as the menu's "Recent Boxes On ⌥".
    var historyEnabled: () -> Bool = { true }
    var onToggleHistory: ((Bool) -> Void)?
    /// The menu's "Show Both Languages", and whether Listen To is on the
    /// microphone. Read-only here, and not drawn by the preview either: they
    /// ride along in the style for the welcome window's demo.
    var bothLanguages: () -> Bool = { false }
    var microphone: () -> Bool = { false }
    /// The menu's Audio Borealis look ("off" for off) and strength, by their
    /// raw names, for the welcome window's demo.
    var borealis: () -> String = { "rainbow" }
    var borealisStrength: () -> String = { "medium" }
    /// Whether non-speech is skipped before it reaches the recogniser. This
    /// window is the only place that changes it.
    var vadEnabled: () -> Bool = { true }
    var onToggleVAD: ((Bool) -> Void)?
    /// Whether a speaker change starts a new box. Also changed only from here.
    var speakerBreaksEnabled: () -> Bool = { false }
    var onToggleSpeakerBreaks: ((Bool) -> Void)?
    /// Whether a saved transcript says who spoke each turn. Only with speaker
    /// changes on, which is where the voices come from.
    var namesSpeakers: () -> Bool = { true }
    var onToggleNamesSpeakers: ((Bool) -> Void)?
    /// Whether the box offers to save the transcript when the captions go
    /// quiet, and for how many seconds. The offer's own Don't Ask Again turns
    /// it off too, and calls `transcriptOfferChanged`.
    var transcriptOffer: () -> Bool = { true }
    var onTranscriptOffer: ((Bool) -> Void)?
    var transcriptOfferDuration: () -> Double = { OverlayController.defaultTranscriptOfferDuration }
    var onTranscriptOfferDuration: ((Double) -> Void)?
    /// Whether the box saves the transcript itself where it would ask, and
    /// says so. Inside the offer: off with it.
    var transcriptAutoSave: () -> Bool = { false }
    var onTranscriptAutoSave: ((Bool) -> Void)?
    /// The folder Save Transcript… opens in, or nil for the one the last
    /// transcript went to.
    var transcriptFolder: () -> URL? = { nil }
    var onTranscriptFolder: ((URL?) -> Void)?
    /// The folder a transcript goes to right now, whichever the popup says:
    /// the chosen one, or the last used one, or Documents. Shown beside it.
    var transcriptDirectory: () -> URL? = { nil }
    /// The format Save Transcript… offers first and Save without asking
    /// writes, or nil for the one the last transcript was saved in.
    var transcriptFormat: () -> TranscriptFormat? = { nil }
    var onTranscriptFormat: ((TranscriptFormat?) -> Void)?
#if DEV_BUILD
    /// Settings ▸ Debug, in development builds only: the live box's app
    /// label also names the speaker the diarizer hears.
    var speakerOnAppLabel: () -> Bool = { false }
    var onSpeakerOnAppLabel: ((Bool) -> Void)?
    /// Shows the trial's last line in the caption box. No button without it.
    var onShowTrialEnded: (() -> Void)?
    /// Brings up the offer to save the transcript now.
    var onShowTranscriptOffer: (() -> Void)?
#endif
    /// Put every overlay setting back to its default. The window rebuilds itself
    /// afterwards, so this only has to change the values.
    var onResetDefaults: (() -> Void)?
    /// A language was chosen: the other open windows redraw themselves in it.
    var onLanguageChange: (() -> Void)?

    private static let width: CGFloat = 430
    private static let inset: CGFloat = 22
    /// The width everything inside a pane is laid out against.
    private static var contentWidth: CGFloat { width - inset * 2 }
    /// Shared by every row's trailing cell, so the numbers line up down the
    /// window whichever kind of row they belong to.
    private static let readoutWidth: CGFloat = 88

    private var window: NSWindow?
    /// `width`, or wider when the header needs it (`install`).
    private var windowWidth = SettingsWindow.width
    /// Scrolls the pane when the screen is too short for it. Always present
    /// rather than installed on demand: a window that is tall enough today is
    /// one display change away from not being, and the scrollers hide
    /// themselves when there is nothing to reach.
    private let paneScroll = WindowFit.scrollView()
    /// The body's height, which is the pane's until the screen runs out.
    private var bodyHeight: NSLayoutConstraint?
    /// Fires when a display is added, removed, rearranged or set to another
    /// resolution — any of which can leave this window taller than the screen
    /// it is on.
    private var screenObserver: NSObjectProtocol?
    /// Holds whichever pane is showing, so the header above it never moves.
    private var body: NSView?
    /// Rows hold their own action closures, so they have to outlive `build`.
    private var rows: [SliderRow] = []
    private var linesRow: NumberRow?
    /// The screen at the top of the UI pane. Nil while that pane has never been
    /// built, and again after the window closes.
    private var preview: SettingsPreview?

    /// The panes, in toolbar order.
    ///
    /// A header built by hand rather than an `NSToolbar`.
    ///
    /// The toolbar gets the shape right and the colours wrong: it tints its own
    /// items and draws its own selection, so there is no way to say "grey until
    /// selected, then full contrast", and in `.preference` style it lays its
    /// items on a material a shade off the window beneath. Fifty lines of view
    /// buys exact control of both.
    private static var panes: [(label: String, symbol: String)] {
        var panes = [
            (L("UI", "Settings tab: how the caption boxes look and behave"), "captions.bubble"),
            (L("Models", "Settings tab: the speech recognition models"), "cpu"),
            (L("Transcript", "Settings tab: the offer to save a transcript, and what a saved one holds"), "doc.text"),
            (L("Shortcuts", "Settings tab: the keys pressed or held for the app's features"), "keyboard"),
            (L("Language", "Settings tab: the language of the app's own menus and windows"), "globe"),
        ]
        #if DEV_BUILD
        // Development copies only, and in English: nobody else ever sees it.
        panes.append(("Debug", "ladybug"))
        #endif
        return panes
    }

    private var stacks: [NSStackView] = []
    private var buttons: [PaneButton] = []
    private var selected = 0

    private let revealSwitch = NSSwitch()
    private let historySwitch = NSSwitch()
    /// Held because a switch's target is weak: without a strong reference the
    /// row is gone by the time the switch is flipped, and nothing hears it.
    private var vadRow: ToggleRow?
    private var speakerRow: ToggleRow?
    private var namesRow: ToggleRow?
    /// The rows each switch governs, dimmed with it.
    private var revealRows: [SliderRow] = []
    private var historyRows: [SliderRow] = []
    private var alignmentRow: SegmentRow?
    /// Governed by the section switch *and* by its own, so it is held apart.
    private var expiryRow: NumberRow?
    private var expiryToggle: ToggleRow?
    /// Settings ▸ Transcript's offer: its switch, and the slider it dims.
    /// The slider needs the stack to clear too, which is UI's to say.
    private let offerSwitch = NSSwitch()
    private var offerRow: SliderRow?
    private var autoSaveRow: ToggleRow?
    private var offerCaption: NSTextField?

    private let cacheReadout = NSTextField(labelWithString: "")
    /// Titled where the pane is built (`modelsRow`), not here: this object
    /// outlives a change of language, and the pane is rebuilt in the new one.
    private let clearButton = NSButton(title: "", target: nil, action: nil)
    /// What the last scan found, and what the button will delete.
    private var removable: [ModelCache.Entry] = []

    func show() {
        // An agent app is never the active application, so the window would
        // otherwise open behind whatever the user is working in — and, having no
        // Dock icon to click, be unreachable except by moving windows aside.
        NSApp.activate(ignoringOtherApps: true)

        if let window {
            window.makeKeyAndOrderFront(nil)
            window.makeFirstResponder(nil)
            return
        }
        let window = build()
        self.window = window
        window.center()
        window.makeKeyAndOrderFront(nil)
        // After keying it, not before: becoming key is when AppKit picks a first
        // responder of its own, and it picks the seconds field — ringed, its
        // contents selected, ready to swallow anything typed at a window nobody
        // aimed at it.
        window.makeFirstResponder(nil)
    }

    /// Torn down rather than hidden, so the next open reads the settings as they
    /// stand — including any changed from the menu in the meantime.
    func windowWillClose(_ notification: Notification) {
        window = nil
        rows = []
        linesRow = nil
        stacks = []
        buttons = []
        body = nil
        // The scroll view outlives the window; the pane it was showing must not.
        paneScroll.documentView = nil
        bodyHeight = nil
        if let screenObserver { NotificationCenter.default.removeObserver(screenObserver) }
        screenObserver = nil
        preview = nil
        revealRows = []
        historyRows = []
        alignmentRow = nil
        expiryRow = nil
        expiryToggle = nil
        vadRow = nil
        speakerRow = nil
        namesRow = nil
        removable = []
        shortcutFields = [:]
        holdPopups = [:]
    }

    /// The model can be switched from the menu while this window sits open, which
    /// changes both what is removable and what must be kept.
    func windowDidBecomeKey(_ notification: Notification) {
        // All of these can be changed from the menu while the window is open.
        // The Models pane's switches cannot, so they are not re-read.
        refreshPreview()
        refreshCacheSize()
    }

    // MARK: - One labelled slider

    /// A slider, its title and its readout, kept together.
    ///
    /// A class rather than three loose views because target/action carries no
    /// context: something has to hold the closure that knows what this particular
    /// slider means, and be retained while the window is open.
    private final class SliderRow: NSObject {
        let title: NSTextField
        let slider = NSSlider()
        let readout = NSTextField(labelWithString: "")

        var cells: [NSView] { [title, slider, readout] }

        private let format: (Double) -> String
        private let apply: (Double) -> Void
        private let snaps: Bool

        /// Dimmed rather than hidden when the feature above is switched off: the
        /// settings should still say what they are, and a section that empties
        /// itself makes the window jump.
        var isEnabled = true {
            didSet {
                slider.isEnabled = isEnabled
                title.textColor = isEnabled ? .labelColor : .disabledControlTextColor
                readout.textColor = isEnabled ? .secondaryLabelColor : .disabledControlTextColor
            }
        }

        init(_ title: String, range: ClosedRange<Double>, value: Double,
             snaps: Bool = false,
             format: @escaping (Double) -> String,
             apply: @escaping (Double) -> Void) {
            self.title = NSTextField(labelWithString: title)
            self.format = format
            self.apply = apply
            self.snaps = snaps
            super.init()

            slider.minValue = range.lowerBound
            slider.maxValue = range.upperBound
            // Clamped, not just assigned: NSSlider silently pins the thumb to the
            // end of its track for an out-of-range value, and the readout would
            // then be the only thing still claiming the old number.
            slider.doubleValue = min(max(value, range.lowerBound), range.upperBound)
            // Live, not on mouse-up: the whole point is to watch the overlay
            // change while the thumb is moving.
            slider.isContinuous = true
            slider.target = self
            slider.action = #selector(changed)

            readout.stringValue = format(slider.doubleValue)
            readout.alignment = .right
            // Tabular figures, or the readout changes width as the digits change
            // and drags the layout around with it.
            readout.font = .monospacedDigitSystemFont(ofSize: NSFont.smallSystemFontSize,
                                                      weight: .regular)
            readout.textColor = .secondaryLabelColor
            readout.setContentHuggingPriority(.defaultLow, for: .horizontal)
            readout.widthAnchor.constraint(equalToConstant: readoutWidth).isActive = true
        }

        @objc private func changed(_ sender: NSSlider) {
            // Snapped by writing the rounded value back to the slider mid-drag,
            // rather than with `allowsTickMarkValuesOnly` — that needs tick marks
            // drawn, and thirty of them across a track read as a comb.
            if snaps { sender.doubleValue = sender.doubleValue.rounded() }
            readout.stringValue = format(sender.doubleValue)
            apply(sender.doubleValue)
        }
    }

    /// A labelled switch with its explanation under it.
    ///
    /// Separate from `SliderRow` rather than a mode of it: this one carries its
    /// own two lines of text and sits full-width, where a slider row is three
    /// columns in a grid shared with its neighbours.
    private final class ToggleRow: NSObject {
        let view: NSStackView
        let control = NSSwitch()
        private let label: NSTextField
        private let sub: NSTextField
        private let apply: (Bool) -> Void

        init(_ title: String, detail: String, value: Bool, width: CGFloat,
             apply: @escaping (Bool) -> Void) {
            self.apply = apply

            let label = NSTextField(labelWithString: title)
            // Wraps, since another language can say it in more words: the
            // row is the pane's width less the switch and the gap to it.
            let sub = NSTextField(wrappingLabelWithString: detail)
            sub.preferredMaxLayoutWidth = width - 60
            label.lineBreakMode = .byTruncatingTail
            label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            self.label = label
            self.sub = sub
            sub.font = .systemFont(ofSize: 11)
            sub.textColor = .secondaryLabelColor

            let text = NSStackView(views: [label, sub])
            text.orientation = .vertical
            text.alignment = .leading
            text.spacing = 1

            // Eats the slack, so the switch is pushed out to the margin instead
            // of sitting against the text.
            let spacer = NSView()
            spacer.setContentHuggingPriority(NSLayoutConstraint.Priority(1), for: .horizontal)

            view = NSStackView(views: [text, spacer, control])
            view.orientation = .horizontal
            view.alignment = .centerY
            view.spacing = 8
            view.widthAnchor.constraint(equalToConstant: width).isActive = true

            super.init()
            control.state = value ? .on : .off
            control.target = self
            control.action = #selector(changed)
        }

        @objc private func changed(_ sender: NSSwitch) { apply(sender.state == .on) }

        var isOn: Bool {
            get { control.state == .on }
            set { control.state = newValue ? .on : .off }
        }

        var isEnabled = true {
            didSet {
                control.isEnabled = isEnabled
                label.textColor = isEnabled ? .labelColor : .disabledControlTextColor
                sub.textColor = isEnabled ? .secondaryLabelColor : .disabledControlTextColor
            }
        }
    }

    /// A choice between a few words, in the sliders' grid: its title in their
    /// label column and the segments where a slider would be.
    private final class SegmentRow: NSObject {
        let title: NSTextField
        let control: NSSegmentedControl
        private let apply: (Int) -> Void

        var cells: [NSView] { [title, control, NSGridCell.emptyContentView] }

        var isEnabled = true {
            didSet {
                control.isEnabled = isEnabled
                title.textColor = isEnabled ? .labelColor : .disabledControlTextColor
            }
        }

        init(_ title: String, labels: [String], selected: Int,
             apply: @escaping (Int) -> Void) {
            self.title = NSTextField(labelWithString: title)
            control = NSSegmentedControl(labels: labels, trackingMode: .selectOne,
                                         target: nil, action: nil)
            self.apply = apply
            super.init()
            control.segmentDistribution = .fillEqually
            control.selectedSegment = selected
            control.setAccessibilityLabel(title)
            control.target = self
            control.action = #selector(changed)
        }

        @objc private func changed(_ sender: NSSegmentedControl) { apply(sender.selectedSegment) }
    }

    /// A whole number: a slider for the common range, and a field for anything
    /// outside it.
    ///
    /// The field is the value, not a readout of the slider. The slider covers
    /// the range anyone actually reaches for; someone who wants more types it,
    /// and the slider then sits at its nearest end rather than pretending to
    /// hold a number it cannot reach. Nothing goes under `floor`, typed or
    /// stepped, nor over `ceiling`, which is there so a long run of digits
    /// cannot overflow whoever turns the value into an `Int`.
    private final class NumberRow: NSObject, NSTextFieldDelegate {
        let title: NSTextField
        let slider = NSSlider()
        private let field = NSTextField()
        private let stepper = NSStepper()
        private let unit: NSTextField?
        private let trailing = NSView()
        private let floor: Double
        private let ceiling: Double
        private let apply: (Double) -> Void

        /// The value the three controls are showing. Kept so an emptied field can
        /// be put back rather than read as nought.
        private var number: Double

        var cells: [NSView] { [title, slider, trailing] }

        var isEnabled = true {
            didSet {
                slider.isEnabled = isEnabled
                field.isEnabled = isEnabled
                stepper.isEnabled = isEnabled
                title.textColor = isEnabled ? .labelColor : .disabledControlTextColor
                unit?.textColor = isEnabled ? .secondaryLabelColor : .disabledControlTextColor
            }
        }

        /// Refuses the keystroke rather than the commit.
        ///
        /// A formatter alone only judges the finished string, so a letter can be
        /// typed, sit there looking accepted, and be thrown away on return.
        /// `isPartialStringValid` is asked about every edit as it happens, so
        /// anything that is not a digit simply never appears.
        private final class DigitsOnly: NumberFormatter {
            override func isPartialStringValid(
                _ partialString: String,
                newEditingString: AutoreleasingUnsafeMutablePointer<NSString?>?,
                errorDescription: AutoreleasingUnsafeMutablePointer<NSString?>?
            ) -> Bool {
                // Empty is allowed through so the field can be cleared to retype;
                // committing it restores the old value rather than reading as 0.
                partialString.isEmpty || partialString.allSatisfy { $0.isASCII && $0.isNumber }
            }
        }

        /// No `unit` puts the field and stepper on the right margin, where the
        /// readouts of the slider rows around it sit.
        init(_ title: String, value: Double, slider range: ClosedRange<Double>,
             floor: Double, ceiling: Double, unit: String? = nil,
             apply: @escaping (Double) -> Void) {
            self.title = NSTextField(labelWithString: title)
            self.unit = unit.map { NSTextField(labelWithString: $0) }
            self.floor = floor
            self.ceiling = ceiling
            self.apply = apply
            self.number = min(max(value.rounded(), floor), ceiling)
            super.init()

            slider.minValue = range.lowerBound
            slider.maxValue = range.upperBound
            slider.isContinuous = true
            slider.target = self
            slider.action = #selector(sliderMoved)

            let formatter = DigitsOnly()
            formatter.minimum = 0
            formatter.allowsFloats = false
            field.formatter = formatter
            field.alignment = .right
            field.font = .monospacedDigitSystemFont(ofSize: NSFont.smallSystemFontSize,
                                                    weight: .regular)
            field.setAccessibilityLabel(title)
            field.delegate = self
            field.target = self
            field.action = #selector(fieldCommitted)
            field.controlSize = .small

            stepper.minValue = floor
            stepper.maxValue = ceiling
            stepper.controlSize = .small
            stepper.increment = 1
            stepper.valueWraps = false
            stepper.target = self
            stepper.action = #selector(stepped)

            if let unit = self.unit {
                unit.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
                unit.textColor = .secondaryLabelColor
            }

            // A plain view rather than a stack, held to a slider's height: the
            // field and stepper stand a few points taller, and a stack would
            // grow to hold them and leave this row taller than its neighbors.
            // Centered on it instead, they reach into the row spacing.
            let views = [field, stepper] + (self.unit.map { [$0] } ?? [])
            trailing.translatesAutoresizingMaskIntoConstraints = false
            var constraints = [
                trailing.widthAnchor.constraint(equalToConstant: readoutWidth),
                trailing.heightAnchor.constraint(equalToConstant: slider.fittingSize.height),
                field.widthAnchor.constraint(equalToConstant: 40),
                field.heightAnchor.constraint(equalToConstant: 19),
            ]
            for (index, view) in views.enumerated() {
                view.translatesAutoresizingMaskIntoConstraints = false
                trailing.addSubview(view)
                constraints.append(view.centerYAnchor.constraint(equalTo: trailing.centerYAnchor))
                if index > 0 {
                    constraints.append(view.leadingAnchor.constraint(
                        equalTo: views[index - 1].trailingAnchor, constant: 4))
                }
            }
            constraints.append(self.unit == nil
                ? stepper.trailingAnchor.constraint(equalTo: trailing.trailingAnchor)
                : field.leadingAnchor.constraint(equalTo: trailing.leadingAnchor))
            NSLayoutConstraint.activate(constraints)

            set(number, notify: false)
        }

        /// One place where all three controls agree.
        ///
        /// The slider parks at whichever end it can reach and the field keeps the
        /// real number, so a value past the slider still shows honestly. One
        /// under the floor is raised to it, and the field shows the floor.
        private func set(_ value: Double, notify: Bool = true) {
            number = min(max(value.rounded(), floor), ceiling)
            field.stringValue = String(Int(number))
            stepper.doubleValue = number
            slider.doubleValue = min(max(number, slider.minValue), slider.maxValue)
            if notify { apply(number) }
        }

        /// A value changed somewhere else, shown without being applied again.
        func show(_ value: Double) { set(value, notify: false) }

        @objc private func sliderMoved(_ sender: NSSlider) { set(sender.doubleValue) }

        @objc private func stepped(_ sender: NSStepper) { set(sender.doubleValue) }

        @objc private func fieldCommitted(_ sender: NSTextField) {
            let typed = sender.stringValue.trimmingCharacters(in: .whitespaces)
            // Cleared and left cleared: put back what was there, rather than
            // reading an empty field as a request for the floor.
            set(typed.isEmpty ? number : sender.doubleValue)
        }

        /// Committed on losing focus as well as on return, or a number typed and
        /// then clicked away from is silently dropped.
        func controlTextDidEndEditing(_ notification: Notification) {
            fieldCommitted(field)
        }
    }

    // MARK: - Building

    private func build() -> NSWindow {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: Self.width, height: 300),
            styleMask: [.titled, .closable],
            backing: .buffered, defer: false)
        window.title = L("Settings", "Settings window title")
        // The titlebar stops drawing its own material, so the window is one
        // colour from the traffic lights to the bottom edge.
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        window.delegate = self
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil, queue: .main
        ) { [weak self] _ in
            guard let self, let window = self.window else { return }
            // Re-measured rather than merely clamped: the screen may have grown,
            // in which case the pane that was scrolling now fits.
            self.show(pane: self.selected, in: window)
        }
        install(into: window)
        return window
    }

    /// Build the controls and hand them to the window, replacing whatever was
    /// there. Called again after a reset: the rows read their values once, at
    /// construction, so the only way to show new ones is to build new rows.
    private func install(into window: NSWindow) {
        stacks = [buildUIStack(), buildModelsStack(), buildTranscriptStack(),
                  buildShortcutsStack(), buildLanguageStack()]
        #if DEV_BUILD
        stacks.append(buildDebugStack())
        #endif
        buttons = Self.panes.enumerated().map { index, pane in
            PaneButton(label: pane.label, symbol: pane.symbol) { [weak self] in
                guard let self, let window = self.window else { return }
                self.show(pane: index, in: window)
            }
        }

        let header = NSStackView(views: buttons)
        header.orientation = .horizontal
        header.spacing = 2
        header.alignment = .centerY
        // Five panes' names in Swedish come to within a few points of the
        // column, and a development copy has a sixth: the window widens to
        // its header rather than clip it, the panes staying the column's width.
        windowWidth = max(Self.width, ceil(header.fittingSize.width) + 24)

        // Centred under the title, in a strip the window background shows
        // through — nothing here draws a surface of its own.
        let headerBar = NSView()
        headerBar.addSubview(header)
        header.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            header.centerXAnchor.constraint(equalTo: headerBar.centerXAnchor),
            header.topAnchor.constraint(equalTo: headerBar.topAnchor, constant: 6),
            header.bottomAnchor.constraint(equalTo: headerBar.bottomAnchor, constant: -10),
        ])

        let divider = NSBox()
        // `.separator` is the one box type that follows the system's own hairline
        // colour in both appearances, rather than being a line we picked.
        divider.boxType = .separator
        divider.translatesAutoresizingMaskIntoConstraints = false

        // Content is swapped inside this, so the header and its rule stay put.
        let body = NSView()
        body.translatesAutoresizingMaskIntoConstraints = false

        paneScroll.translatesAutoresizingMaskIntoConstraints = false
        body.addSubview(paneScroll)
        let height = body.heightAnchor.constraint(equalToConstant: 0)
        // Under `windowSizeStayPut`, so the constraint never moves the window
        // itself: at any priority above it, Auto Layout resized the window to
        // a taller pane before the animation could, and fought every frame of
        // one to a shorter pane. The window is sized in `show(pane:)`, animated
        // the way the update window's states are, and while it moves the body
        // gives way; nothing else in the column does (see the hugging below).
        // `fittingSize` still counts it: it measures down to priority 50.
        height.priority = NSLayoutConstraint.Priority(rawValue:
            NSLayoutConstraint.Priority.windowSizeStayPut.rawValue - 10)
        bodyHeight = height
        NSLayoutConstraint.activate([
            paneScroll.topAnchor.constraint(equalTo: body.topAnchor),
            paneScroll.leadingAnchor.constraint(equalTo: body.leadingAnchor),
            paneScroll.trailingAnchor.constraint(equalTo: body.trailingAnchor),
            paneScroll.bottomAnchor.constraint(equalTo: body.bottomAnchor),
            height,
        ])

        for fixed in [headerBar, divider] {
            fixed.setContentHuggingPriority(.required, for: .vertical)
            fixed.setContentCompressionResistancePriority(.required, for: .vertical)
        }
        let root = NSStackView(views: [headerBar, divider, body])
        root.orientation = .vertical
        root.spacing = 0
        root.alignment = .centerX
        root.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            headerBar.widthAnchor.constraint(equalTo: root.widthAnchor),
            divider.widthAnchor.constraint(equalTo: root.widthAnchor),
            body.widthAnchor.constraint(equalToConstant: Self.width),
        ])

        window.contentView = root
        self.body = body
        show(pane: selected, in: window)
        window.makeFirstResponder(nil)
    }

    /// Swap in one pane and fit the window to it.
    ///
    /// Per pane, not to the tallest of them: Models is a good deal shorter than
    /// UI, and sizing both to the maximum leaves it in a window mostly full of
    /// nothing.
    ///
    /// And never taller than the screen. A window sized to its content alone
    /// runs off a short display with its lower half unreachable — there is no
    /// title bar down there to drag it back by, and the controls that are cut
    /// off are simply gone. What does not fit scrolls instead.
    private func show(pane index: Int, in window: NSWindow) {
        guard index < stacks.count, let bodyHeight else { return }
        selected = index
        for (i, button) in buttons.enumerated() { button.isSelected = i == index }

        let stack = stacks[index]
        // Guarded, because this is called again on every screen change: setting
        // the same document view twice would leave a second copy of these
        // constraints behind each time.
        if paneScroll.documentView !== stack {
            paneScroll.documentView = stack
            NSLayoutConstraint.activate([
                stack.topAnchor.constraint(equalTo: paneScroll.contentView.topAnchor),
                stack.leadingAnchor.constraint(equalTo: paneScroll.contentView.leadingAnchor),
                stack.trailingAnchor.constraint(equalTo: paneScroll.contentView.trailingAnchor),
            ])
        }

        // What the window costs with nothing in the body at all: the header, its
        // rule, and the title bar. Measured rather than assumed, so a change to
        // the header does not quietly eat into the room left for the pane.
        bodyHeight.constant = 0
        window.layoutIfNeeded()
        let chrome = (window.contentView?.fittingSize.height ?? 0)
            + WindowFit.chrome(of: window)

        let room = max(200, WindowFit.available(for: window) - chrome)
        let wanted = stack.fittingSize.height
        bodyHeight.constant = min(wanted, room)

        // `frameRect(forContentRect:)` does the titlebar arithmetic; keeping the
        // top edge is what stops the window walking up and down the screen as
        // panes of different heights are selected.
        let content = NSRect(x: 0, y: 0, width: windowWidth,
                             height: window.contentView?.fittingSize.height ?? 0)
        var frame = window.frameRect(forContentRect: content)
        frame.origin.x = window.frame.minX
        frame.origin.y = window.frame.maxY - frame.height
        // Holding the top edge is right until it puts the bottom off the screen,
        // which on a short display is exactly what it does.
        frame = WindowFit.clamped(frame, on: window)
        // Animated from one pane's height to the next once the window is up;
        // opened, it simply starts at its size.
        let animates = window.isVisible && frame != window.frame
        // No scroller flashing in and out as the pane passes through heights
        // it would scroll at; `syncScrolling` puts it back as it should be.
        if animates { paneScroll.hasVerticalScroller = false }
        window.setFrame(frame, display: true, animate: animates)
        paneScroll.hasVerticalScroller = true
        window.layoutIfNeeded()
        // A pane that fits does not scroll at all.
        WindowFit.syncScrolling(paneScroll)
        // And one that does opens at its first control, not its last.
        WindowFit.scrollToTop(paneScroll)
    }

    // MARK: - Header button

    /// One pane selector: symbol over label, grey until selected.
    ///
    /// Every colour here is semantic — `secondaryLabelColor` reads grey against
    /// either appearance, `labelColor` is white on dark and near-black on light,
    /// and the selected pill is `quaternaryLabelColor`, which is a wash over
    /// whatever is behind it rather than a chosen grey that would be invisible
    /// in one mode and heavy in the other.
    private final class PaneButton: NSView {
        private let icon = NSImageView()
        private let caption = NSTextField(labelWithString: "")
        private let onClick: () -> Void

        var isSelected = false {
            didSet {
                guard isSelected != oldValue else { return }
                restyle()
                needsDisplay = true
            }
        }

        init(label: String, symbol: String, onClick: @escaping () -> Void) {
            self.onClick = onClick
            super.init(frame: .zero)
            wantsLayer = true

            icon.image = NSImage(
                systemSymbolName: symbol, accessibilityDescription: label)?
                .withSymbolConfiguration(.init(pointSize: 17, weight: .regular))
            icon.imageScaling = .scaleNone

            caption.stringValue = label
            caption.font = .systemFont(ofSize: 11)
            caption.alignment = .center

            let stack = NSStackView(views: [icon, caption])
            stack.orientation = .vertical
            stack.spacing = 3
            stack.alignment = .centerX
            stack.translatesAutoresizingMaskIntoConstraints = false
            addSubview(stack)
            NSLayoutConstraint.activate([
                stack.topAnchor.constraint(equalTo: topAnchor, constant: 7),
                stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -6),
                stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
                stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
                widthAnchor.constraint(greaterThanOrEqualToConstant: 62),
            ])
            restyle()
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("not used") }

        private func restyle() {
            let tint: NSColor = isSelected ? .labelColor : .secondaryLabelColor
            icon.contentTintColor = tint
            caption.textColor = tint
        }

        override func draw(_ dirtyRect: NSRect) {
            guard isSelected else { return }
            NSColor.quaternaryLabelColor.setFill()
            NSBezierPath(roundedRect: bounds, xRadius: 7, yRadius: 7).fill()
        }

        override func mouseDown(with event: NSEvent) { onClick() }

        // The pointer should say these are pressable.
        override func resetCursorRects() {
            addCursorRect(bounds, cursor: .pointingHand)
        }
    }

    /// An empty section stack, and the `section` helper that fills it.
    ///
    /// Returned as a pair so both panes lay out identically: same insets, same
    /// spacing, same rule for the gap between sections.
    private static func makeStack()
        -> (NSStackView, (String, String, NSView, NSView?) -> Void) {
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 6
        stack.edgeInsets = NSEdgeInsets(top: inset, left: inset, bottom: inset, right: inset)
        stack.translatesAutoresizingMaskIntoConstraints = false

        // Spacing keyed off whatever is currently last, rather than an index into
        // the stack — adding a section in the middle must not silently move the
        // gap somewhere else.
        func section(_ title: String, _ detail: String, _ content: NSView,
                     _ accessory: NSView?) {
            if let last = stack.arrangedSubviews.last {
                stack.setCustomSpacing(20, after: last)
            }
            stack.addArrangedSubview(headerRow(title, accessory: accessory))
            stack.addArrangedSubview(caption(detail))
            stack.addArrangedSubview(content)
        }
        return (stack, section)
    }

    private func buildUIStack() -> NSStackView {
        let size = revealSize()

        let opacity = SliderRow(
            L("Fade", "Settings slider under Pointer Reveal: how much of the box fades away under the pointer, 50% to 100%"), range: Double(SubtitleView.minMaskStrength)...1,
            value: Double(revealOpacity()),
            format: { LF("%lld%%", Int(($0 * 100).rounded())) },
            apply: { [weak self] in
                self?.onRevealOpacity?(CGFloat($0))
                self?.syncPreview(.reveal, changed: [.revealOpacity])
            })

        let width = SliderRow(
            L("Width"), range: 200...1600, value: Double(size.width),
            format: { LF("%lld pt", Int($0.rounded())) },
            apply: { [weak self] in
                guard let self else { return }
                self.onRevealSize?(NSSize(width: $0.rounded(), height: self.revealSize().height))
                self.syncPreview(.reveal, changed: [.revealSize])
            })

        let height = SliderRow(
            L("Height"), range: 100...1000, value: Double(size.height),
            format: { LF("%lld pt", Int($0.rounded())) },
            apply: { [weak self] in
                guard let self else { return }
                self.onRevealSize?(NSSize(width: self.revealSize().width, height: $0.rounded()))
                self.syncPreview(.reveal, changed: [.revealSize])
            })

        // Five on the slider, which is all most screens want; a tall one can
        // type more. Never under one: a box allowed no lines never fits a word.
        let lines = NumberRow(
            L("Lines", "Settings slider: how many lines of text a caption box holds"),
            value: Double(maxLines()), slider: 1...5, floor: 1, ceiling: 99) { [weak self] in
                self?.onMaxLines?(Int($0))
                self?.syncPreview(.lines, changed: [.maxLines])
            }
        linesRow = lines

        let background = SliderRow(
            L("Background", "Settings slider: how solid the box behind the caption text is"), range: 0...1, value: Double(boxOpacity()),
            format: { LF("%lld%%", Int(($0 * 100).rounded())) },
            apply: { [weak self] in
                self?.onBoxOpacity?(CGFloat($0))
                self?.syncPreview(.background, changed: [.boxOpacity])
            })

        // Whole points: the difference between 6 and 6.4 is not one anyone can
        // see, and a readout that says so is noise.
        let blur = SliderRow(
            L("Blur", "Settings slider: how much the picture behind the box is blurred"), range: 0...Double(Pill.maxBackdropBlur), value: Double(backdropBlur()),
            snaps: true,
            format: { $0 < 0.5 ? L("blur|Off", "Readout of the Blur slider at zero: no blur") : LF("%lld pt", Int($0.rounded())) },
            apply: { [weak self] in
                self?.onBackdropBlur?(CGFloat($0.rounded()))
                self?.syncPreview(.blur, changed: [.blur])
            })

        // Whole seconds, for the same reason.
        let hide = SliderRow(
            L("Hide after", "Settings slider: how long the caption box stays up after nothing new is said"),
            range: OverlayController.textIdleTimeouts.lowerBound...OverlayController.textIdleTimeouts.upperBound,
            value: hideAfter(), snaps: true,
            format: { LP("%lld seconds", one: "%lld second", Int($0.rounded())) },
            apply: { [weak self] in
                self?.onHideAfter?($0.rounded())
                self?.syncPreview(.hide, changed: [])
            })

        // The track runs one stop past the last number, and that stop is
        // Unlimited. The setting itself is a sentinel there, not this stop's
        // ordinal, so the slider maps in both directions — and `SliderRow`'s
        // clamp already pins a sentinel-sized value to the end of the track.
        let unlimitedStop = 31.0
        let depth = SliderRow(
            L("Keep", "Settings slider: how many finished boxes are kept for ⌥ to bring back"), range: 0...unlimitedStop,
            value: historyDepth() == OverlayController.unlimitedHistoryDepth
                ? unlimitedStop : Double(historyDepth()),
            snaps: true,
            format: {
                switch Int($0.rounded()) {
                case 0: return L("recent boxes|Off", "Readout of the Keep slider at zero: no recent boxes are kept")
                case Int(unlimitedStop): return "∞"
                case let n: return LP("%lld boxes", one: "%lld box", n)
                }
            },
            apply: { [weak self] in
                let stop = Int($0.rounded())
                self?.onHistoryDepth?(stop == Int(unlimitedStop)
                                      ? OverlayController.unlimitedHistoryDepth : stop)
                self?.syncPreview(.keep, changed: [.historyDepth])
            })

        let dimness = SliderRow(
            L("Text", "Settings slider: how strong the recent boxes' text is next to the live box's"), range: Double(HistoryPillView.minTextOpacity)...1,
            value: Double(historyTextOpacity()),
            format: { LF("%lld%%", Int(($0 * 100).rounded())) },
            apply: { [weak self] in
                self?.onHistoryTextOpacity?(CGFloat($0))
                self?.syncPreview(.dimness, changed: [.historyTextOpacity])
            })

        // Start and end are the sides of the widest box the stack holds, read in
        // the text's direction, so Start is the right for Arabic captions.
        let alignments = StackLayout.Alignment.allCases
        let align = SegmentRow(
            L("Align", "Settings choice: which side the recent boxes line up on, under the live caption box"),
            labels: alignments.map(Self.title(of:)),
            selected: alignments.firstIndex(of: historyAlignment()) ?? 0) { [weak self] index in
                self?.onHistoryAlignment?(alignments[index])
                self?.syncPreview(.alignment, changed: [.historyAlignment])
            }
        alignmentRow = align

        rows = [background, blur, hide, opacity, width, height, depth, dimness]
        // The labels' column, as wide as the widest label in the app's
        // language and never narrower than English needs, so the sliders
        // still line up from one section to the next.
        let titles = rows.map(\.title) + [lines.title, align.title, NSTextField(labelWithString: L("Clear after")),
                                          NSTextField(labelWithString: Self.offerDurationTitle)]
        Self.labelWidth = max(84, ceil(titles.map(\.fittingSize.width).max() ?? 0))

        let (stack, section) = Self.makeStack()

        // Above everything, because everything below it is a description of it.
        let screen = SettingsPreview()
        preview = screen
        screen.translatesAutoresizingMaskIntoConstraints = false
        stack.addArrangedSubview(screen)
        NSLayoutConstraint.activate([
            screen.widthAnchor.constraint(equalToConstant: Self.contentWidth),
            screen.heightAnchor.constraint(equalToConstant: SettingsPreview.displayHeight),
        ])
        screen.apply(currentStyle())

        section(L("Subtitle Box"),
                Shortcuts.say(L("How many lines a box fills before it clears and starts a new one, "
                + "how solid the box behind the text is, how far the picture "
                + "under it is softened, and how long it stays up once nothing new "
                + "is said. The ⌥ stack follows these, a shade less solid.")),
                Self.grid([lines.cells, background.cells, blur.cells, hide.cells]), nil)
        revealSwitch.target = self
        revealSwitch.action = #selector(toggleReveal)
        revealSwitch.state = revealEnabled() ? .on : .off
        revealRows = [opacity, width, height]

        section(L("Pointer Reveal and Click-Through", "Settings section and menu switch: the box turning see-through under the mouse pointer, and clicks passing through it to the app underneath"),
                Shortcuts.say(L("How much of the box disappears under the pointer, and how far the "
                + "hole around it reaches. Clicks go through to the app underneath; "
                + "hold ⇧ to keep the box solid and drag it. Turned off, the box "
                + "takes clicks and drags without ⇧.")),
                Self.grid(revealRows.map(\.cells)), revealSwitch)
        syncRevealEnabled()
        historySwitch.target = self
        historySwitch.action = #selector(toggleHistory)
        historySwitch.state = historyEnabled() ? .on : .off
        historyRows = [depth, dimness]

        // 20 seconds to 5 minutes on the slider; someone who wants an hour
        // types it. Never under `minHistoryExpiry`: the box offers to save the
        // transcript in the last seconds before the stack goes, and needs a
        // quiet spell ahead of that.
        let expiry = NumberRow(
            L("Clear after", "Settings slider label: how long the recent boxes are kept after nothing is said"),
            value: historyExpiry(), slider: OverlayController.minHistoryExpiry...300,
            floor: OverlayController.minHistoryExpiry, ceiling: 86_400,
            unit: L("sec", "Short for seconds, after a number field")) { [weak self] in
            self?.onHistoryExpiry?($0)
            self?.syncPreview(.expiry, changed: [.historyExpiry])
        }
        let expires = ToggleRow(
            L("Forget the stack when idle", "Settings switch: clear the recent boxes after a quiet spell"),
            detail: L("Otherwise the stack is kept until you pause or quit."),
            value: historyExpires(), width: Self.contentWidth) { [weak self] on in
                self?.onHistoryExpires?(on)
                self?.syncHistoryEnabled()
                self?.syncOfferEnabled()
                self?.syncPreview(.expiry, changed: [.historyExpires])
            }
        expiryRow = expiry
        expiryToggle = expires

        let recent = NSStackView(views: [
            Self.grid(historyRows.map(\.cells) + [align.cells]), expires.view,
            Self.grid([expiry.cells]),
        ])
        recent.orientation = .vertical
        recent.alignment = .leading
        recent.spacing = 10

        section(L("Recent Boxes"),
                Shortcuts.say(L("How many finished boxes ⌥ can bring back and scroll through, "
                + "how far their text sits behind the live one's, and which side "
                + "they line up on.")),
                recent, historySwitch)
        syncHistoryEnabled()

        let reset = NSButton(title: L("Reset All Settings…"), target: self,
                             action: #selector(resetDefaults))
        reset.bezelStyle = .rounded
        stack.setCustomSpacing(22, after: stack.arrangedSubviews.last!)
        stack.addArrangedSubview(reset)

        return stack
    }

    private func buildModelsStack() -> NSStackView {
        let (stack, section) = Self.makeStack()

        let rowWidth = Self.contentWidth
        let vad = ToggleRow(
            L("Skip non-speech", "Settings switch: music and noise are not transcribed"), detail: L("Stops music reaching the recognizer."),
            value: vadEnabled(), width: rowWidth) { [weak self] in self?.onToggleVAD?($0) }
        let speakers = ToggleRow(
            L("New box on speaker change", "Settings switch: a new caption box starts when a different person speaks"), detail: L("Runs a second model on the Neural Engine."),
            value: speakerBreaksEnabled(), width: rowWidth) { [weak self] in
                self?.onToggleSpeakerBreaks?($0)
                self?.namesRow?.isEnabled = $0
            }
        vadRow = vad
        speakerRow = speakers

        let toggles = NSStackView(views: [vad.view, speakers.view])
        toggles.orientation = .vertical
        toggles.alignment = .leading
        toggles.spacing = 10

        section(L("Recognition", "Settings section: speech recognition"),
                L("Both decide what reaches the recognizer, so switching either one "
                + "reloads the engine: a pause of a few seconds, and a download "
                + "the first time speaker changes are turned on."),
                toggles, nil)

        section(L("Downloaded Models"),
                L("Every model you try stays downloaded. This removes the ones "
                + "nothing is using; the one in use is never touched."),
                modelsRow(), nil)

        return stack
    }

    // MARK: - Transcript

    /// The offer's slider label, measured with the UI pane's so every grid's
    /// sliders line up.
    private static var offerDurationTitle: String {
        L("Show for", "Settings slider: how long the offer to save the transcript stays in the box")
    }

    private func buildTranscriptStack() -> NSStackView {
        let (stack, section) = Self.makeStack()

        let duration = SliderRow(
            Self.offerDurationTitle,
            range: OverlayController.transcriptOfferDurations.lowerBound
                ... OverlayController.transcriptOfferDurations.upperBound,
            value: transcriptOfferDuration(), snaps: true,
            format: { LP("%lld seconds", one: "%lld second", Int($0.rounded())) },
            apply: { [weak self] in self?.onTranscriptOfferDuration?($0.rounded()) })
        offerRow = duration
        offerSwitch.target = self
        offerSwitch.action = #selector(toggleOffer)
        offerSwitch.state = transcriptOffer() ? .on : .off

        // Said only while it holds: the offer needs the stack to clear.
        let needsExpiry = Self.caption(
            L("Needs Forget the stack when idle, under UI.",
              "Settings ▸ Transcript; Forget the stack when idle is the switch under Settings ▸ UI, name it as that switch does"))
        offerCaption = needsExpiry

        let autoSave = ToggleRow(
            L("Save without asking", "Settings switch: the transcript is saved where the box would offer to save it"),
            detail: L("The transcript goes to the Save Location, in the Format below, "
                      + "and the box says so, with Show in Finder. If the session goes on, "
                      + "the same file is kept up to date.",
                      "Settings ▸ Transcript; Save Location and Format are the sections below, Show in Finder the box's button, name them as they are"),
            value: transcriptAutoSave(), width: Self.contentWidth) { [weak self] in
                self?.onTranscriptAutoSave?($0)
            }
        autoSaveRow = autoSave

        let offer = NSStackView(views: [autoSave.view, Self.grid([duration.cells]), needsExpiry])
        offer.orientation = .vertical
        offer.alignment = .leading
        offer.spacing = 10

        section(L("Offer to Save", "Settings section: the caption box asking to save the transcript"),
                L("After a minute or more of captions, when the sound stops or the "
                  + "recent boxes are about to clear, the box asks to save a transcript. "
                  + "Save Transcript… is always in the menu, whether it asks or not."),
                offer, offerSwitch)
        syncOfferEnabled()

        fillFolderPopup()
        folderPopup.target = self
        folderPopup.action = #selector(chooseFolder)
        folderButton.isBordered = false
        folderButton.imagePosition = .imageLeading
        folderButton.target = self
        folderButton.action = #selector(openFolder)
        folderButton.setAccessibilityHelp(L("Show in Finder"))
        // A long name gives way, from the middle, before the popup does.
        folderButton.cell?.lineBreakMode = .byTruncatingMiddle
        folderButton.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let location = NSStackView(views: [folderPopup, folderButton])
        location.orientation = .horizontal
        location.alignment = .centerY
        location.spacing = 12
        location.widthAnchor.constraint(lessThanOrEqualToConstant: Self.contentWidth).isActive = true
        section(L("Save Location", "Settings section: the folder a transcript is saved to"),
                L("Where Save Transcript… opens. Last Used Folder is the one the previous "
                  + "transcript went to, Documents the first time.",
                  "Settings ▸ Transcript; Save Transcript… is the menu item, Last Used Folder the popup's first choice, name them as they are"),
                location, nil)

        formatPopup.removeAllItems()
        formatPopup.addItem(withTitle: L("Last Used Format", "Settings popup: save transcripts in the format the previous one was saved in"))
        formatPopup.menu?.addItem(.separator())
        for format in TranscriptFormat.allCases {
            formatPopup.addItem(withTitle: format.title)
            formatPopup.lastItem?.representedObject = format.rawValue
        }
        if let format = transcriptFormat(),
           let index = TranscriptFormat.allCases.firstIndex(of: format) {
            formatPopup.selectItem(at: index + 2)
        } else {
            formatPopup.selectItem(at: 0)
        }
        formatPopup.target = self
        formatPopup.action = #selector(chooseFormat)
        section(L("Format", "Settings section: the file format a transcript is saved in"),
                L("What Save Transcript… offers first, and what Save without asking writes. "
                  + "Last Used Format is the one the previous transcript was saved in, "
                  + "Plain Text the first time.",
                  "Settings ▸ Transcript; Save Transcript… is the menu item, Save without asking the switch above, Last Used Format the popup's first choice, Plain Text a format; name them as they are"),
                formatPopup, nil)

        let names = ToggleRow(
            L("Name speakers in saved transcripts", "Settings switch: a saved transcript marks each turn with Speaker 1, Speaker 2 and so on"),
            detail: L("When more than one person speaks, each turn starts with Speaker 1, Speaker 2… SRT files leave them out."),
            value: namesSpeakers(), width: Self.contentWidth) { [weak self] in
                self?.onToggleNamesSpeakers?($0)
            }
        // The voices come from speaker changes; without them there is nobody
        // to name.
        names.isEnabled = speakerBreaksEnabled()
        namesRow = names

        section(L("Speakers", "Settings section: who spoke, in a saved transcript"),
                L("Voices are told apart only with New box on speaker change, under Models.",
                  "Settings ▸ Transcript; New box on speaker change is the switch under Settings ▸ Models, name it as that switch does"),
                names.view, nil)

        return stack
    }

    /// Last Used Format, then each format.
    private let formatPopup = NSPopUpButton()

    @objc private func chooseFormat(_ sender: NSPopUpButton) {
        onTranscriptFormat?((sender.selectedItem?.representedObject as? String)
            .flatMap(TranscriptFormat.init(rawValue:)))
    }

    /// Last Used Folder, the chosen folder if there is one, and a way to
    /// choose another.
    private let folderPopup = NSPopUpButton()

    private func fillFolderPopup() {
        folderPopup.removeAllItems()
        folderPopup.addItem(withTitle: L("Last Used Folder", "Settings popup: save transcripts where the previous one was saved"))
        folderPopup.menu?.addItem(.separator())
        if let folder = transcriptFolder() {
            folderPopup.addItem(withTitle: FileManager.default.displayName(atPath: folder.path))
            let icon = NSWorkspace.shared.icon(forFile: folder.path)
            icon.size = NSSize(width: 16, height: 16)
            folderPopup.lastItem?.image = icon
            folderPopup.lastItem?.toolTip = folder.path
            folderPopup.lastItem?.representedObject = folder
            // Selected before the separator goes in after it, which would
            // otherwise be the last item, and the popup would show nothing.
            folderPopup.select(folderPopup.lastItem)
            folderPopup.menu?.addItem(.separator())
        } else {
            folderPopup.selectItem(at: 0)
        }
        folderPopup.addItem(withTitle: L("Choose Folder…", "Settings popup: pick the folder transcripts are saved to"))
        syncFolderButton()
    }

    /// Beside the popup, the folder transcripts go to now, in the secondary
    /// color of a value rather than a control's; a click opens it in Finder.
    /// With Last Used Folder it says which that is; with a folder chosen it
    /// names it again, or the last used one if the chosen one has gone.
    private let folderButton = NSButton(title: "", target: nil, action: nil)

    private func syncFolderButton() {
        let folder = transcriptDirectory()
        folderButton.isHidden = folder == nil
        guard let folder else { return }
        let icon = NSWorkspace.shared.icon(forFile: folder.path)
        icon.size = NSSize(width: 16, height: 16)
        folderButton.image = icon
        folderButton.attributedTitle = NSAttributedString(
            string: FileManager.default.displayName(atPath: folder.path),
            attributes: [.foregroundColor: NSColor.secondaryLabelColor,
                         .font: NSFont.systemFont(ofSize: NSFont.systemFontSize)])
        folderButton.toolTip = folder.path
    }

    @objc private func openFolder(_ sender: NSButton) {
        guard let folder = transcriptDirectory() else { return }
        NSWorkspace.shared.open(folder)
    }

    /// A transcript was saved: the last used folder may be another one now.
    func transcriptSaved() { syncFolderButton() }

    @objc private func chooseFolder(_ sender: NSPopUpButton) {
        guard let item = sender.selectedItem else { return }
        if item === sender.lastItem {
            pickFolder()
        } else if item.representedObject == nil {
            onTranscriptFolder?(nil)
            fillFolderPopup()
        }
    }

    /// Opens on the folder chosen before, else the last used one. Cancelled, the popup goes
    /// back to what it said.
    private func pickFolder() {
        let open = NSOpenPanel()
        open.canChooseDirectories = true
        open.canChooseFiles = false
        open.canCreateDirectories = true
        open.allowsMultipleSelection = false
        open.prompt = L("Choose", "Folder picker button: use this folder for saved transcripts")
        open.directoryURL = transcriptDirectory()
        let done: (NSApplication.ModalResponse) -> Void = { [weak self] response in
            guard let self else { return }
            if response == .OK, let url = open.url {
                self.onTranscriptFolder?(url)
            }
            self.fillFolderPopup()
        }
        if let window {
            open.beginSheetModal(for: window, completionHandler: done)
        } else {
            done(open.runModal())
        }
    }

    @objc private func toggleOffer(_ sender: NSSwitch) {
        onTranscriptOffer?(sender.state == .on)
        syncOfferEnabled()
    }

    /// The offer's own Don't Ask Again was pressed: the switch follows, if
    /// the window is open.
    func transcriptOfferChanged() {
        offerSwitch.state = transcriptOffer() ? .on : .off
        syncOfferEnabled()
    }

    /// The slider and Save without asking dim with the switch, and with the stack set never to
    /// clear, when there is no offer either way. The note under it says so
    /// only then.
    private func syncOfferEnabled() {
        let expires = expiryToggle?.isOn ?? historyExpires()
        offerSwitch.isEnabled = expires
        offerRow?.isEnabled = expires && offerSwitch.state == .on
        autoSaveRow?.isEnabled = expires && offerSwitch.state == .on
        offerCaption?.isHidden = expires
    }

    // MARK: - Shortcuts

    private var shortcutFields: [ShortcutAction: ShortcutField] = [:]
    private var holdPopups: [Hold: NSPopUpButton] = [:]
    /// Under the fields: why the keys just typed were refused.
    private let shortcutProblem = NSTextField(wrappingLabelWithString: "")
    private let restoreShortcutsButton = NSButton(title: "", target: nil, action: nil)

    private func buildShortcutsStack() -> NSStackView {
        let (stack, section) = Self.makeStack()

        let pressLabels = ShortcutAction.allCases.map { Self.rowLabel($0.title) }
        let holdTitles = [
            Hold.stack: L("Recent Boxes"),
            Hold.drag: L("Move the Box", "Settings ▸ Shortcuts: the key held to pick up the caption box and drag it"),
            Hold.peek: L("Original Language", "Settings ▸ Shortcuts: the key held to show the original language in place of the translation"),
        ]
        let holdLabels = Hold.allCases.map { Self.rowLabel(holdTitles[$0] ?? "") }
        // One label column for both grids, so the fields and the popups start
        // on the same line.
        let labelWidth = (pressLabels + holdLabels).map { ceil($0.intrinsicContentSize.width) }.max() ?? 0

        shortcutFields = [:]
        var pressRows: [[NSView]] = []
        for (action, label) in zip(ShortcutAction.allCases, pressLabels) {
            let field = ShortcutField(title: action.title)
            field.combo = action.combo
            field.onRecord = { [weak self] combo in
                if let combo {
                    // Pressed with the stack up, so with its key down: Search
                    // has it, whatever else was typed.
                    let combo = action == .search
                        ? KeyCombo(keyCode: combo.keyCode, modifiers: combo.modifiers.union(Hold.stack.key.flag))
                        : combo
                    if let problem = Shortcuts.problem(with: combo, for: action) { return problem }
                    Shortcuts.set(combo, for: action)
                } else {
                    Shortcuts.set(nil, for: action)
                }
                self?.syncShortcuts()
                return nil
            }
            field.onProblem = { [weak self] message in
                self?.shortcutProblem.stringValue = message ?? ""
                self?.shortcutProblem.isHidden = message == nil
            }
            shortcutFields[action] = field
            pressRows.append([label, field])
        }
        shortcutProblem.font = .systemFont(ofSize: 11)
        shortcutProblem.textColor = .systemRed
        shortcutProblem.preferredMaxLayoutWidth = Self.contentWidth
        shortcutProblem.isHidden = true
        let press = NSStackView(views: [Self.shortcutGrid(pressRows, labelWidth: labelWidth), shortcutProblem])
        press.orientation = .vertical
        press.alignment = .leading
        press.spacing = 8

        section(L("Keys to Press", "Settings section: shortcuts that work in any app"),
                Shortcuts.say(L("These work from any app, and those keys no longer reach it. Click "
                  + "one and type new keys; ⌫ removes it, ⎋ leaves it as it was. Search "
                  + "is pressed with the recent boxes up, so it always includes their key, ⌥.",
                  "Settings ▸ Shortcuts; Search is the Search Recent Boxes shortcut, ⌥ the key held for the recent boxes")),
                press, nil)

        holdPopups = [:]
        var holdRows: [[NSView]] = []
        for (hold, label) in zip(Hold.allCases, holdLabels) {
            let popup = NSPopUpButton()
            popup.autoenablesItems = false
            for key in HoldKey.allCases {
                popup.addItem(withTitle: key.title)
                popup.lastItem?.representedObject = key.rawValue
                if let refusal = hold.refusal(of: key) {
                    popup.lastItem?.isEnabled = false
                    popup.lastItem?.toolTip = refusal
                }
            }
            popup.target = self
            popup.action = #selector(chooseHoldKey(_:))
            popup.identifier = NSUserInterfaceItemIdentifier(hold.rawValue)
            holdPopups[hold] = popup
            holdRows.append([label, popup])
        }
        syncHoldPopups()

        section(L("Keys to Hold", "Settings section: keys held down over the captions"),
                L("Held over the captions, these leave other apps their keys. Each "
                  + "needs a key of its own: pick one another uses, and the two swap."),
                Self.shortcutGrid(holdRows, labelWidth: labelWidth), nil)

        restoreShortcutsButton.title = L("Restore Default Shortcuts", "Settings ▸ Shortcuts button: every shortcut and held key back to how it started")
        restoreShortcutsButton.bezelStyle = .push
        restoreShortcutsButton.target = self
        restoreShortcutsButton.action = #selector(restoreShortcuts)
        restoreShortcutsButton.isEnabled = !Shortcuts.areDefaults
        if let last = stack.arrangedSubviews.last { stack.setCustomSpacing(20, after: last) }
        stack.addArrangedSubview(restoreShortcutsButton)
        return stack
    }

    private func syncShortcuts() {
        for (action, field) in shortcutFields { field.combo = action.combo }
        restoreShortcutsButton.isEnabled = !Shortcuts.areDefaults
    }

    private func syncHoldPopups() {
        for (hold, popup) in holdPopups {
            popup.selectItem(at: HoldKey.allCases.firstIndex(of: hold.key) ?? 0)
        }
    }

    /// A held key changed, and maybe another's with it, and Search's: the
    /// whole window is built again, after the popup's menu has finished with
    /// it, since the UI pane's captions name the held keys too.
    @objc private func chooseHoldKey(_ sender: NSPopUpButton) {
        guard let hold = sender.identifier.flatMap({ Hold(rawValue: $0.rawValue) }),
              let key = (sender.selectedItem?.representedObject as? String).flatMap(HoldKey.init(rawValue:))
        else { return }
        Shortcuts.set(key, for: hold)
        DispatchQueue.main.async { [weak self] in
            guard let self, let window = self.window else { return }
            self.install(into: window)
        }
    }

    @objc private func restoreShortcuts() {
        Shortcuts.restoreDefaults()
        shortcutProblem.isHidden = true
        // Not from inside the button's own action: it is one of the views
        // being replaced.
        DispatchQueue.main.async { [weak self] in
            guard let self, let window = self.window else { return }
            self.install(into: window)
        }
    }

    private static func rowLabel(_ text: String) -> NSTextField {
        let label = NSTextField(labelWithString: text)
        label.alignment = .right
        return label
    }

    /// Label and control, the labels' column as wide as the widest label in
    /// the pane, and the controls their own width rather than stretched.
    private static func shortcutGrid(_ rows: [[NSView]], labelWidth: CGFloat) -> NSGridView {
        let grid = NSGridView(views: rows)
        grid.rowSpacing = 8
        grid.columnSpacing = 10
        grid.yPlacement = .center
        grid.column(at: 0).xPlacement = .trailing
        grid.column(at: 0).width = labelWidth
        grid.column(at: 1).xPlacement = .leading
        grid.translatesAutoresizingMaskIntoConstraints = false
        return grid
    }

    // MARK: - Language

    /// The popup's choices: the system's, then the translations, in order.
    private let languagePopup = NSPopUpButton()

    private func buildLanguageStack() -> NSStackView {
        let (stack, section) = Self.makeStack()

        languagePopup.removeAllItems()
        languagePopup.addItem(withTitle: L("System Language", "Language popup: follow the language macOS is set to"))
        languagePopup.menu?.addItem(.separator())
        for language in AppLanguage.all {
            languagePopup.addItem(withTitle: language.name)
            languagePopup.lastItem?.representedObject = language.code
        }
        if let chosen = AppLanguage.chosen,
           let index = AppLanguage.all.firstIndex(where: { $0.code == chosen }) {
            languagePopup.selectItem(at: index + 2)
        } else {
            languagePopup.selectItem(at: 0)
        }
        languagePopup.target = self
        languagePopup.action = #selector(chooseLanguage)

        section(L("Language"),
                L("The language of Subtitles' menus and windows. What is transcribed and "
                  + "what it is translated into are set in the menu, under Language / Models "
                  + "and Translate To.", "Settings ▸ Language; Language / Models and Translate To are the app's menu items, name them as the menu does"),
                languagePopup, nil)
        return stack
    }

    #if DEV_BUILD
    // MARK: - Debug

    /// Kept for the row's closure, like the other panes' rows.
    private var debugRows: [ToggleRow] = []

    private func buildDebugStack() -> NSStackView {
        let (stack, section) = Self.makeStack()
        let speaker = ToggleRow(
            "Speaker on the app label",
            detail: "The live box's app name also says which speaker the diarizer hears.",
            value: speakerOnAppLabel(), width: Self.contentWidth) { [weak self] in
                self?.onSpeakerOnAppLabel?($0)
            }
        debugRows = [speaker]
        section("Diarization",
                "Needs New box on speaker change, under Models. The number is the "
                + "diarizer's own, counted from 1.",
                speaker.view, nil)

        let offer = NSButton(title: "Show Save Transcript Offer", target: self,
                             action: #selector(showTranscriptOffer))
        offer.bezelStyle = .push
        var buttons: [NSView] = [offer]
        if onShowTrialEnded != nil {
            let trial = NSButton(title: "Show Trial Ended Caption", target: self,
                                 action: #selector(showTrialEnded))
            trial.bezelStyle = .push
            buttons.append(trial)
        }
        let row = NSStackView(views: buttons)
        row.orientation = .vertical
        row.alignment = .leading
        row.spacing = 8
        // The trial's sentence only where its button is: the 0BSD edition
        // has neither (PLAN.md §25).
        var captionsDetail = "The offer to save the transcript, as if Clear after were its length "
            + "away; with nothing said yet, two sample boxes stand in. Needs the "
            + "offer and Clear after on."
        if onShowTrialEnded != nil {
            captionsDetail += " And the line an expired trial ends with, button and hold "
                + "included, taken down when the hold runs out; nothing is paused."
        }
        section("Captions", captionsDetail, row, nil)
        return stack
    }

    @objc private func showTrialEnded() { onShowTrialEnded?() }
    @objc private func showTranscriptOffer() { onShowTranscriptOffer?() }
    #endif

    /// Switched at once, this window included: rebuilt in the new language
    /// on the same pane, after the popup's menu has finished with it.
    @objc private func chooseLanguage(_ sender: NSPopUpButton) {
        let code = sender.selectedItem?.representedObject as? String
        DispatchQueue.main.async { [weak self] in
            AppLanguage.switchTo(code) {
                guard let self else { return }
                if let window = self.window {
                    window.title = L("Settings")
                    self.install(into: window)
                }
                self.onLanguageChange?()
            }
        }
    }

    /// Confirmed, and specific about its reach: everything above goes back to
    /// default, and the model, language and audio source — which are settings
    /// too, and expensive ones to re-choose — do not.
    @objc private func resetDefaults() {
        guard let window else { return }
        let alert = NSAlert()
        alert.messageText = L("Reset all settings to their defaults?")
        alert.informativeText =
            L("Lines, the pointer reveal, how many recent boxes are kept, the text "
            + "size and the overlay's position all go back to how they started.") + "\n\n"
            + L("Your model, language and audio source are left alone, and no "
            + "downloaded models are removed.")
        alert.alertStyle = .warning
        alert.addButton(withTitle: L("Reset"))
        alert.addButton(withTitle: L("Cancel"))
        alert.buttons[0].hasDestructiveAction = true
        alert.buttons[0].keyEquivalent = ""
        alert.buttons[1].keyEquivalent = "\r"

        alert.beginSheetModal(for: window) { [weak self] response in
            guard let self, response == .alertFirstButtonReturn else { return }
            self.onResetDefaults?()
            // Rebuild rather than nudge each control: the rows read their values
            // at construction, so new values need new rows.
            self.install(into: window)
            // A change to every field, for whatever follows them.
            self.applyStyle(changed: Set(PreviewStyle.Field.allCases))
        }
    }

    /// The clear button and the size it would reclaim, on one line.
    private func modelsRow() -> NSView {
        clearButton.title = L("Clear Model Cache…")
        clearButton.target = self
        clearButton.action = #selector(clearCache)
        clearButton.bezelStyle = .rounded
        clearButton.controlSize = .regular

        cacheReadout.font = .monospacedDigitSystemFont(ofSize: NSFont.smallSystemFontSize,
                                                       weight: .regular)
        cacheReadout.textColor = .secondaryLabelColor

        let row = NSStackView(views: [clearButton, cacheReadout])
        row.orientation = .horizontal
        row.spacing = 10
        row.alignment = .centerY
        refreshCacheSize()
        return row
    }

    /// Sizing a cache directory means walking every file in it, which is a
    /// gigabyte of `.mlmodelc` on a good day — off the main thread, with the
    /// button disabled until the answer arrives so it cannot delete a list it has
    /// not finished building.
    private func refreshCacheSize() {
        let keeping = modelsInUse()
        removable = []
        clearButton.isEnabled = false
        cacheReadout.stringValue = L("Checking…")

        DispatchQueue.global(qos: .userInitiated).async {
            let found = ModelCache.removable(keeping: keeping)
            let total = found.reduce(0) { $0 + $1.bytes }
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.removable = found
                self.clearButton.isEnabled = !found.isEmpty
                self.cacheReadout.stringValue = found.isEmpty
                    ? L("Nothing unused", "Next to Clear Model Cache: no downloaded model is unused")
                    : LF("%@ to reclaim", ModelCache.format(total))
            }
        }
    }

    /// Confirmed first, and specifically: the list says what goes, by name and
    /// size. Removing hundreds of megabytes that have to come back over the
    /// network is not something to do on a stray click.
    @objc private func clearCache() {
        guard !removable.isEmpty, let window else { return }
        let doomed = removable
        let total = doomed.reduce(0) { $0 + $1.bytes }

        let alert = NSAlert()
        alert.messageText = LP("Remove %lld unused models?", one: "Remove %lld unused model?", doomed.count)
        alert.informativeText =
            doomed.map { "\($0.name) (\(ModelCache.format($0.bytes)))" }.joined(separator: "\n")
            + "\n\n" + LF("Frees %@. Any of these downloads again the next time you select it.",
                          ModelCache.format(total))
        alert.alertStyle = .warning
        alert.addButton(withTitle: L("Remove"))
        alert.addButton(withTitle: L("Cancel"))
        alert.buttons[0].hasDestructiveAction = true
        // Return picks Cancel, not Remove: the destructive button should have to
        // be aimed at.
        alert.buttons[0].keyEquivalent = ""
        alert.buttons[1].keyEquivalent = "\r"

        alert.beginSheetModal(for: window) { [weak self] response in
            guard let self, response == .alertFirstButtonReturn else { return }
            let failed = ModelCache.remove(doomed)
            self.refreshCacheSize()
            guard !failed.isEmpty else { return }
            let problem = NSAlert()
            problem.messageText = L("Some models could not be removed")
            problem.informativeText = failed.joined(separator: "\n")
            problem.alertStyle = .warning
            problem.beginSheetModal(for: window, completionHandler: nil)
        }
    }

    @objc private func toggleReveal(_ sender: NSSwitch) {
        onToggleReveal?(sender.state == .on)
        syncRevealEnabled()
        syncPreview(.reveal, changed: [.revealEnabled])
    }

    @objc private func toggleHistory(_ sender: NSSwitch) {
        onToggleHistory?(sender.state == .on)
        syncHistoryEnabled()
        syncPreview(.keep, changed: [.historyEnabled])
    }

    // MARK: - The preview

    /// Called with the style whenever the preview is drawn to it, and the
    /// fields the change was to — a control touched here, the menu changing
    /// something, every field for a reset, none for a redraw that changed
    /// nothing, such as the window becoming key. The welcome window's demo
    /// follows the overlay through it (main.swift), the way the preview does:
    /// this window is where every change to the box's look already reports,
    /// whether or not it is open.
    var onStyleChange: ((PreviewStyle, Set<PreviewStyle.Field>) -> Void)?

    /// Everything the preview draws, read back from the same getters the rows
    /// read. Assembled fresh on every edit rather than tracked: the menu can
    /// change half of these while this window is open, and a copy kept here
    /// would be the stale one. The welcome window's demo is seeded from the
    /// same call, so the box it draws is this one too.
    func currentStyle() -> PreviewStyle {
        PreviewStyle(
            fontSize: fontSize(),
            maxLines: maxLines(),
            boxOpacity: boxOpacity(),
            blur: backdropBlur(),
            hideAfter: hideAfter(),
            revealOpacity: revealOpacity(),
            revealSize: revealSize(),
            revealEnabled: revealEnabled(),
            historyEnabled: historyEnabled(),
            historyDepth: historyDepth(),
            historyTextOpacity: historyTextOpacity(),
            historyAlignment: historyAlignment(),
            historyExpiry: historyExpiry(),
            historyExpires: historyExpires(),
            iconStyle: iconStyle(),
            textAlignment: textAlignment(),
            theme: theme(),
            bothLanguages: bothLanguages(),
            microphone: microphone(),
            borealis: borealis(),
            borealisStrength: borealisStrength())
    }

    /// Something the menu changed, or may have: re-read the two switches it
    /// can flip, and redraw the preview from the getters. Whether or not the
    /// window is open — what follows the style through `onStyleChange` is
    /// not in it. `changed` names the field the menu changed, if one did.
    func refreshPreview(changed: Set<PreviewStyle.Field> = []) {
        linesRow?.show(Double(maxLines()))
        revealSwitch.state = revealEnabled() ? .on : .off
        syncRevealEnabled()
        historySwitch.state = historyEnabled() ? .on : .off
        syncHistoryEnabled()
        applyStyle(changed: changed)
    }

    /// A control was touched: show what it did, and say what it does.
    private func syncPreview(_ topic: PreviewTopic, changed: Set<PreviewStyle.Field>) {
        applyStyle(changed: changed)
        preview?.explain(topic)
    }

    /// The preview drawn from the getters, and whatever else follows them told
    /// which fields were changed.
    private func applyStyle(changed: Set<PreviewStyle.Field>) {
        let style = currentStyle()
        preview?.apply(style)
        onStyleChange?(style, changed)
    }

    /// Dim each section's dials when the feature itself is switched off.
    private func syncRevealEnabled() {
        let on = revealSwitch.state == .on
        for row in revealRows { row.isEnabled = on }
    }

    private func syncHistoryEnabled() {
        let on = historySwitch.state == .on
        for row in historyRows { row.isEnabled = on }
        alignmentRow?.isEnabled = on
        expiryToggle?.isEnabled = on
        // Two gates: the section's, and the expiry's own.
        expiryRow?.isEnabled = on && expiryToggle?.isOn == true
    }

    /// A section title, optionally with a control pinned to the right of it.
    ///
    /// Given an explicit width because the enclosing stack is leading-aligned and
    /// would otherwise size this row to its label, leaving the switch tucked
    /// against the text instead of out at the margin.
    private static func headerRow(_ text: String, accessory: NSView?) -> NSView {
        let label = header(text)
        guard let accessory else { return label }
        let spacer = NSView()
        spacer.setContentHuggingPriority(NSLayoutConstraint.Priority(1), for: .horizontal)
        let row = NSStackView(views: [label, spacer, accessory])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 8
        row.widthAnchor.constraint(equalToConstant: contentWidth).isActive = true
        return row
    }

    private static func header(_ text: String) -> NSTextField {
        let label = NSTextField(labelWithString: text)
        label.font = .systemFont(ofSize: 13, weight: .semibold)
        return label
    }

    private static func caption(_ text: String) -> NSTextField {
        let label = NSTextField(wrappingLabelWithString: text)
        label.font = .systemFont(ofSize: 11)
        label.textColor = .secondaryLabelColor
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        // Pinned to the content width rather than left to the stack. A
        // leading-aligned stack fixes only the leading edge of what it holds, so
        // a wrapping label takes whatever room is going and runs straight through
        // the trailing inset — which is why the descriptions reached the window
        // edge while the sliders beside them stopped short.
        label.preferredMaxLayoutWidth = contentWidth
        label.widthAnchor.constraint(equalToConstant: contentWidth).isActive = true
        return label
    }

    /// The labels' column in every grid: 84, "Background" in English, or
    /// wider for a language whose longest label is (`buildUIStack`).
    private static var labelWidth: CGFloat = 84

    /// Title, slider and readout in three aligned columns, so the sliders of
    /// different sections still line up with each other.
    private static func title(of alignment: StackLayout.Alignment) -> String {
        switch alignment {
        case .start: return L("stack alignment|Start", "Settings choice under Align: the recent boxes line up on the side their lines start from")
        case .center: return L("stack alignment|Center", "Settings choice under Align: the recent boxes are centered on the live box")
        case .end: return L("stack alignment|End", "Settings choice under Align: the recent boxes line up on the side their lines end at")
        }
    }

    private static func grid(_ rows: [[NSView]]) -> NSGridView {
        let grid = NSGridView(views: rows)
        grid.rowSpacing = 8
        grid.columnSpacing = 10
        // Centered, not the default top: a number field and its stepper stand
        // taller than a slider, and would otherwise hang below it.
        grid.yPlacement = .center
        grid.column(at: 0).xPlacement = .trailing
        // Wide enough for the longest label, and fixed rather than sized to
        // content so the sliders line up across sections that do not share a
        // grid.
        grid.column(at: 0).width = labelWidth
        grid.column(at: 1).xPlacement = .fill
        grid.column(at: 2).xPlacement = .trailing
        grid.translatesAutoresizingMaskIntoConstraints = false
        // Spans the pane, so the sliders stretch and the readouts sit on the same
        // right margin as everything else rather than wherever the widest row
        // happened to end.
        grid.widthAnchor.constraint(equalToConstant: contentWidth).isActive = true
        return grid
    }
}
