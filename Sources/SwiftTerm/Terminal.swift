//
//  Terminal.swift
//  SwiftTerm
//
//  Created by Miguel de Icaza on 3/27/19.
//  Copyright © 2019 Miguel de Icaza. All rights reserved.
//
// TODO: review every place that sets cursor to use setCursor
// TODO: audit every location to use restrictCursor

import Foundation

#if TESTFLIGHT || DEBUG
#if os(iOS)
import Core
#endif
#endif

/**
 * Progress state for OSC 9;4 progress reporting sequences
 */
public enum ProgressState: Int {
    case hide = 0           // Hide the progress bar
    case normal = 1         // Normal progress
    case error = 2          // Error state (typically shown in red)
    case indeterminate = 3  // Indeterminate/spinning progress
    case warning = 4        // Warning state (typically shown in yellow)
}

/**
 * A desktop notification requested with OSC 99 (the kitty notification protocol),
 * delivered once all of its chunks have arrived
 */
public struct DesktopNotification {
    /// Identifier chosen by the application, nil when it gave none
    public let identifier: String?
    public let title: String
    public let body: String
    /// 0 is low, 1 normal and 2 critical, nil when the application gave none
    public let urgency: Int?
}

/**
 * The terminal delegate is a protocol that must be implemented by a class
 * that would provide a user interface for the terminal, and it is used by the
 * `Terminal` to notify of important changes on the underlying terminal
 */
public protocol TerminalDelegate {
    
    /**
     * Invoked to request that the cursor be shown
     */
    func showCursor (source: Terminal)

    /**
     * Invoked to request that the cursor be shown
     */
    func hideCursor (source: Terminal)

    /**
     * This method is invoked when the terminal needs to set the title for the window,
     * a UI toolkit would react by setting the terminal title in the window or any other
     * user visible element.
     *
     * The default implementation does nothing.
     */
    func setTerminalTitle (source: Terminal, title: String)

    /**
     * This method is invoked when the terminal needs to set the title for the minimized icon,
     * a UI toolkit would react by setting the terminal title in the icon or any other
     * user visible element
     *
     * The default implementation does nothing.
     */
    func setTerminalIconTitle (source: Terminal, title: String)

    /**
     * These are various commands that are sent by the client.  They are rare,
     * and if you do not know what to return, just return nil, the terminal
     * will return a suitable value.
     *
     * The response string needs to be suitable for the Xterm CSI Ps ; Ps ; Ps t command
     * see the WindowManipulationCommand enumeration for those that need to return values
     *
     * The default implementation does nothing.
     */
    @discardableResult
    func windowCommand (source: Terminal, command: Terminal.WindowManipulationCommand) -> [UInt8]?

    /**
     * Returns the size of one cell in the units kitty graphics clients address
     * (protocol pixels), which sizes a placement that does not give both a column
     * and a row count and clamps its pixel offsets.   It should agree with the cell
     * size reported for CSI 16 t, rounded the same way.   It is called on the
     * queue that drives the terminal, so it must not measure fonts.
     *
     * The default implementation returns nil, in which case such a placement
     * covers one cell for each column and row it asked for.
     */
    func cellSizeInPixels (source: Terminal) -> (width: Int, height: Int)?

    /**
     * Returns the cell size in the same units as `cellSizeInPixels` before it is
     * rounded, for the side of a placement the client left to the aspect ratio
     * (only a column or only a row count).   A client cannot compute that side
     * itself, and a renderer that lays it out with the exact cell then gets the
     * box it fills.   Also called on the queue that drives the terminal.
     *
     * The default implementation returns nil, which uses `cellSizeInPixels`.
     */
    func exactCellSizeInPixels (source: Terminal) -> (width: Double, height: Double)?

    /**
     * Invoked when a kitty graphics animation needs the terminal to advance at
     * `deadlineUptimeNanoseconds` (the `DispatchTime.uptimeNanoseconds` clock).
     * Once the deadline passes, call `kittyAnimationTimerFired(serial:)` on the
     * queue that drives the terminal, holding the terminal weakly.   A serial that
     * is no longer current is ignored, so only the latest request matters.   A host
     * that skips requests for a while, for example while the terminal is hidden,
     * calls `kittyResumeAnimationTimer()` to start the schedule again.
     *
     * The default implementation does nothing, which leaves animations on their current frame.
     */
    func kittyAnimationTimerRequested (source: Terminal, deadlineUptimeNanoseconds: UInt64, serial: UInt64)

    /**
     * This method is invoked when the terminal dimensions have changed in response
     * to an escape sequence that triggers a terminal resize, the user interface toolkit
     * should attempt to accomodate the new window size
     *
     * TODO: This is not wired up
     *
     * The default implementation does nothing.
     */
    func sizeChanged (source: Terminal)
    
    /**
     * Sends the byte data to the client connected to the terminal (in terminal emulation
     * documentation, this is the "host")
     */
    func send (source: Terminal, data: ArraySlice<UInt8>)
    
    // callbacks
    
    /// Callback - the window was scrolled, new yDisplay passed
    /// The default implementation does nothing.
    func scrolled (source: Terminal, yDisp: Int)
    
    /// Callback a newline was generated
    /// The default implementation does nothing.
    func linefeed (source: Terminal)
    
    /// This method is invoked when the buffer changes from Normal to Alternate, or Alternate to Normal
    /// The default implementation does nothing.
    func bufferActivated (source: Terminal)

    /// This method is invoked when synchronized output mode (mode 2026) is enabled or disabled.
    /// When enabled, the terminal should defer screen updates until the mode is disabled.
    /// The default implementation does nothing.
    func synchronizedOutputModeChanged (source: Terminal, enabled: Bool)

    /// Should raise the bell
    /// The default implementation does nothing.
    func bell (source: Terminal)
    
    /**
     * This is invoked when the selection has changed, or has been turned on.   The status is
     * available in `terminal.selection.active`, and the range relative to the buffer is
     * in `terminal.selection.start` and `terminal.selection.end`
     *
     * The default implementation does nothing.
     */
    func selectionChanged (source: Terminal)
    
    /// Called when line y changes content and is not called when lines change due to scrolling.
    /// The y coordinate is from the start of the buffer not start of visible screen.
    ///
    /// This can be called multiple times for the same line and work should be coalesced.
    func lineChange(source: Terminal, y: Int)
    
    /**
     * This method should return `true` if operations that can read the buffer back should be allowed,
     * otherwise, return false.   This is useful to run some applications that attempt to checksum the
     * contents of the screen (unit tests)
     *
     * The default implementation returns `true`
     */
    func isProcessTrusted (source: Terminal) -> Bool
    
    /**
     * This method is invoked when the `mouseMode` property has changed, and gives the UI
     * a chance to update any tracking capabilities that are required in the toolkit or no longer
     * required to provide the events.
     *
     * The default implementation ignores the mouse change
     */
    func mouseModeChanged (source: Terminal)

    /**
     * This method is invoked when a request to change the cursor style has been issued
     * by client application.
     */
    func cursorStyleChanged (source: Terminal, newStyle: CursorStyle)
    
    /**
     * This method is invoked when the client application has issued a command to report
     * its current working directory (this is done with the OSC 7 command).   The value can be
     * read by accessing the `hostCurrentDirectory` property.
     *
     * The default implementaiton does nothing.
     */
    func hostCurrentDirectoryUpdated (source: Terminal)
    
    /**
     * This method is invoked when the client application has issued a command to report
     * its current document (this is done with the OSC 6 command).   The value can be
     * read by accessing the `hostCurrentDocument` property.
     *
     * The default implementaiton does nothing.
     */
    func hostCurrentDocumentUpdated (source: Terminal)
    
    /**
     * This method is invoked when a color in the 0..255 palette has been redefined, if the
     * front-end keeps a cache or uses indexed rendering, it should update the color
     * with the new values.   If the value of idx is nil, this means all the ansi colors changed
     */
    func colorChanged (source: Terminal, idx: Int?)
    
    /**
     * The view should try to set the foreground color to the provided color
     */
    func setForegroundColor (source: Terminal, color: TermColor)
    
    /**
     * The view should try to set the background color to the provided color
     */
    func setBackgroundColor (source: Terminal, color: TermColor)
    
    /**
     * This should return the current foreground and background colors to
     * report.   These answer the OSC 10 and OSC 11 queries, so a front-end that
     * renders with its own colors rather than the ones the engine tracks should
     * return what it actually draws.
     */
    func getColors (source: Terminal) -> (foreground: TermColor, background: TermColor)

    /**
     * This should return the color the cursor is drawn with, to answer the OSC 12
     * query.   Returning nil reports the text foreground color, which is what
     * xterm uses when no cursor color has been configured.
     */
    func getCursorColor (source: Terminal) -> TermColor?

    /**
     * This should return the color used for the 0..255 palette entry `index` to
     * answer the OSC 4 query, so the reply describes what is being rendered
     * rather than the palette the engine keeps.
     */
    func getPaletteColor (source: Terminal, index: Int) -> TermColor

    /**
    * This method is invoked when the client application (iTerm2) has issued a OSC 1337.
    *
    * The default implementaiton does nothing.
    */
    func iTermContent (source: Terminal, _ content: String)
    
    /**
    * This method is invoked when the client application has issued a OSC 52
    * to put data on the clipboard.
    *
    * The default implementation does nothing.
    */
    func clipboardCopy(source: Terminal, _ content: Data)
    
    /**
     * Invoked when client application issues OSC 777 to show notification.
     *
     * The default implementation does nothing.
     */
    func notify(source: Terminal, _ title: String, _ body: String)

    /**
     * Invoked when client application issues an OSC 99 desktop notification
     * (kitty protocol) and all of its chunks have arrived.
     *
     * The default implementation calls notify(source:_:_:) with the title and body.
     */
    func desktopNotification(source: Terminal, _ notification: DesktopNotification)

    /**
     * Invoked when client application issues OSC 9;4 progress reporting sequence.
     * Progress value is 0-100 (ignored when state is indeterminate)
     *
     * The default implementation does nothing.
     */
    func progressUpdate(source: Terminal, state: ProgressState, progress: Int)

    /**
     * Invoked with the current OSC 7501 records after a report or a removal changed them.
     * It runs where the terminal is fed, with the terminal state as it is after the change.
     * Record text is untrusted plain text.
     *
     * The default implementation does nothing.
     */
    func programStatusChanged(source: Terminal, records: [TerminalProgramStatus])

    /**
     * This method is invoked when the client application sends an ENQ (Enquiry) control code (0x05).
     * The terminal should respond with an answerback string.
     *
     * The default implementation returns an empty string.
     */
    func enquire(source: Terminal) -> String
    
}

/**
 * The `Terminal` class provides the terminal emulation engine, and can be used to feed data to the
 * terminal emulator.   Typically users will intereact with a higher-level implementation that provides a
 * UI toolkit-specific rendering and connects the input to the UI toolkit.
 *
 * A front-end would draw the contents of the terminal, and take input from the user, which is in turn
 * either mapped to one of the public APIs here, or if it is user input is passed to the `feed`  methods here.
 *
 * The terminal is also connected to a backend that is conneted to the client, and data from this
 * client is fed into the emulator by calling the `sendResponse method`
 *
 * The behavior of the terminal is configured by implementing the `TerminalDelegate` protocol
 * that is provided in the constructor call.
 */
open class Terminal {
    let MINIMUM_COLS = 2
    let MINIMUM_ROWS = 1
    // combining marks past this many scalars in one cell are dropped
    let MAXIMUM_CELL_SCALARS = 32
    
    /// The current terminal columns (counting from 1)
    public private(set) var cols : Int = 80
    
    /// The current terminal rows (counting from 1)
    public private(set) var rows : Int = 25
    var tabStopWidth : Int = 8
    var options: TerminalOptions

    /// Per-terminal table interning multi-scalar graphemes, replacing the former
    /// process-global statics on `CharData`. Confined to this engine (which the
    /// host drives on a single serial queue) so it needs no locking.
    let graphemes = GraphemeTable ()

    /// Per-terminal registry for `TinyAtom` payloads (OSC 8 urls, inline images),
    /// replacing the former process-global statics on `TinyAtom`.
    let atoms = AtomTable ()

    /// Per-terminal table of the underline colours (SGR 58) that
    /// `Attribute.underlineColorIndex` points into.
    let underlineColors = UnderlineColorTable ()

    /// The underline colour (SGR 58) of an attribute from this terminal, nil when none is set.
    public func underlineColor (of attribute: Attribute) -> Attribute.Color? {
        underlineColors.color (for: attribute.underlineColorIndex)
    }

    // The current buffers
    var buffers : BufferSet!
    
    // Whether the terminal is operating in application keypad mode
    var applicationKeypad : Bool = false
    // Whether the terminal is operating in application cursor mode
    public var applicationCursor : Bool = false

    // kitty keyboard protocol flag stacks, one per screen so an application
    // that pushes flags on the alternate screen (nvim does) cannot leave the
    // shell's main screen stuck in the mode if it dies without popping.
    // each stack has a base entry of 0 that pop never removes.
    var kittyKeyboardStackMain: [Int] = [0]
    var kittyKeyboardStackAlt: [Int] = [0]

    // kitty graphics protocol images and placements for both screens, see KittyGraphics.swift
    var kittyGraphicsState = KittyGraphicsState ()
    // true while either screen holds a kitty placement, a cheap guard for the scroll hooks
    var hasKittyPlacements = false
    // identifies the current kitty animation timer request; bumped when the schedule
    // is replaced and on close, so a stale fire is ignored
    var kittyAnimationTimerSerial: UInt64 = 0

    // the kitty keyboard protocol progressive-enhancement bits we implement;
    // 1 is "disambiguate escape codes" which sends the Esc key as CSI 27 u
    // and meta-modified keys as CSI codepoint;modifiers u so that a raw ESC
    // byte followed by a key can no longer be mistaken for a meta chord
    static let supportedKittyKeyboardFlags = 1

    /// Active kitty keyboard protocol flags for the current screen
    public var kittyKeyboardFlags: Int {
        let alt = buffers?.isAlternateBuffer ?? false
        return (alt ? kittyKeyboardStackAlt : kittyKeyboardStackMain).last ?? 0
    }

    /// xterm modifyOtherKeys level set through XTMODKEYS (CSI > 4 ; Pv m), 0 when off.
    /// tmux asks for it to tell keys such as Ctrl+Enter from their legacy bytes
    public private(set) var modifyOtherKeys: Int = 0
    
    // You can ignore most of the defaults set here, the function
    // reset() will do that again
    var sendFocus: Bool = false
    var cursorHidden : Bool = false
    
    /// Controls the origin mode (DECOM), when set, the screen is limited to the top and bottom margins
    var originMode: Bool = false
    
    /// Controls whether it is possible to set left and right margin modes
    var marginMode: Bool = false

    /// Returns true if horizontal margins are active and constrain the scrollable area
    var hasHorizontalMargins: Bool {
        marginMode && (buffer.marginLeft > 0 || buffer.marginRight < cols - 1)
    }

    /// Saved state for the origin mode
    var savedOriginMode : Bool = false
    var savedMarginMode: Bool = false
    
    var insertMode : Bool = false
    public var bracketedPasteMode : Bool = false
    public var synchronizedOutputMode: Bool = false

    var charset : [UInt8:String]? = nil
    var gcharset : Int = 0
    var wraparound : Bool = false
    var savedWraparound : Bool = false
    var reverseWraparound: Bool = false
    var savedReverseWraparound: Bool = false
    var tdel : TerminalDelegate!
    public weak var tmuxDelegate: TerminalTmuxDelegate?
    // OSC 7501 records, see ProgramStatus.swift
    var programStatusStore = TerminalProgramStatusStore()
    // the tmux pane the records came from, kept while control mode restarts
    var programStatusPaneId: String?
    // the start of an OSC from a background tmux pane that the next %output completes
    var tmuxBackgroundPaneTails = [String: [UInt8]]()

    /// Cheap per-feed activity counters for the render layer: how many visible
    /// glyphs were inserted and how many line-erase operations (EL/ED) ran
    /// since the last reset, plus whether the feed switched screen buffers or
    /// wiped the display. A feed that erases lines without printing a single
    /// glyph is one half of an erase-then-redraw repaint cycle, which is what
    /// a client needs to recognize to coalesce rendering; a buffer switch or
    /// full clear signals the foreground application changed.
    public struct FeedStats {
        public var glyphs = 0
        public var lineErases = 0
        public var appTransition = false
    }
    public internal(set) var feedStats = FeedStats()

    public func resetFeedStats () {
        feedStats = FeedStats()
    }

    var curAttr : Attribute = CharData.defaultAttr
    var gLevel: UInt8 = 0
    var cursorBlink: Bool = false
    
    var allow80To132 = false
    
    var parser : EscapeSequenceParser
    
    var refreshStart = Int.max
    var refreshEnd = -1
    var scrollInvariantRefreshStart = Int.max
    var scrollInvariantRefreshEnd = -1
    var userScrolling = false
    var lineFeedMode = true
    
    // Installed colors are the 16 values that can be changed dynamically by the host
    var installedColors: [TermColor]
    // The blueprint for the colors, computed based on the installed colors
    var defaultAnsiColors: [TermColor]
    // The active set of colors (based on the blueprint)
    var ansiColors: [TermColor]
    
    // Control codes provides an API to send either 8bit sequences or 7bit sequences for C0 and C1 depending on the terminal state
    var cc: CC
    
    /// This variable if set, contains an URI representing the host and directory of the process running in the terminal
    /// it is often used by applciations to track the working directory.   It might be nil, or might not be correct, the
    /// contents are entirely under the control of the remote application, and require the terminal to be trusted
    /// (see the `isProcessTrusted` method in the `TerminalDelegate`).  When this is set the
    /// `hostCurrentDirectoryUpdated` method on the delegate is invoked.
    public private(set) var hostCurrentDirectory: String? = nil
    
    /// This variable if set, contains an URI representing the host and current document of the process
    /// running in the terminal.   It might be nil, or might not be correct, the
    /// contents are entirely under the control of the remote application, and require the terminal to be trusted
    /// (see the `isProcessTrusted` method in the `TerminalDelegate`).  When this is set the
    /// `hostCurrentDocumentUpdated` method on the delegate is invoked.
    public private(set) var hostCurrentDocument: String? = nil
    
    // The requested conformance from DECSCL command
    enum TerminalConformance {
        case vt100
        case vt200
        case vt300
        case vt400
        case vt500
    }
    
    // The mouse coordinates can be encoded in a number of ways, and obey to historical
    // upgrades to the protocol, but also attempts at fixing limitations of the different
    // encodings.
    enum MouseProtocolEncoding {
        // The default x10 mode is limited to coordinates up to 223.
        // (255-32).   The other modes solve this limitaion
        case x10
        
        // Extends the range of a coordinate to 2015 by using UTF-8 encoding of the
        // coordinate value.   This encoding is troublesome for applications that
        // do not support utf8 input.
        case utf8
        
        // The response uses CSI < ButtonValue ; Px ; Py [Mm]
        case sgr

        // Different response style, with possible ambiguities, not recommended
        case urxvt
    }
    
    // The protocol encoding for the terminal
    var mouseProtocol: MouseProtocolEncoding = .x10

    // This is used to track if we are setting the colors, to prevent a
    // recursive invocation (nativeForegroundColor sets the terminal
    // color, which in turn broadcasts the request for a change)
    var settingFgColor = false, settingBgColor = false

    /// This tracks the current foreground color for the application.
    public var foregroundColor: TermColor = TermColor.defaultForeground {
        didSet {
            if settingFgColor {
                return
            }
            settingFgColor = true
            tdel.setForegroundColor(source: self, color: foregroundColor)
            settingFgColor = false
        }
    }
    /// This tracks the current background color for the application.
    public var backgroundColor: TermColor = TermColor.defaultBackground {
        didSet {
            if settingBgColor {
                return
            }
            settingBgColor = true
            tdel.setBackgroundColor(source: self, color: backgroundColor)
            settingBgColor = false
        }
    }
    
    ///
    /// Represents the mouse operation mode that the terminal is currently using and higher level
    /// implementations should use the functions in this enumeration to determine what events to
    /// send
    public enum MouseMode {
        /// No mouse events are reported
        case off
        
        /// X10 Compatibility mode - only sends events in button press
        case x10
        
        /// VT200, also known as Normal Tracking Mode - sends both press and release events
        case vt200
        
        /// ButtonEventTracking - In addition to sending button press and release events, it sends motion events when the button is pressed
        case buttonEventTracking
        
        /// Sends button presses, button releases, and motion events regardless of the button state
        case anyEvent
        
        // Unsupported modes:
        // - vt200Highlight, this can deadlock the terminal
        // - declocator, rarely used
        
        /// Returns true if you should send a button press event (separate from release)
        func sendButtonPress () -> Bool
        {
            self == .vt200 || self == .buttonEventTracking || self == .anyEvent
        }
        
        /// Returns true if you should send the button release event
        func sendButtonRelease () -> Bool
        {
            self != .off
        }
        
        /// Returns true if you should send a motion event when a button is pressed
        func sendButtonTracking () -> Bool
        {
            self == .buttonEventTracking || self == .anyEvent
        }
        
        /// Returns true if you should send a motion event, regardless of button state
        public func sendMotionEvent () -> Bool
        {
            self == .anyEvent
        }
        
        /// Returns true if the modifiers should be encoded
        public func sendsModifiers() -> Bool {
            self == .vt200 || self == .buttonEventTracking || self == .anyEvent
        }
    }
    
    public private(set) var mouseMode: MouseMode = .off {
        didSet {
            tdel.mouseModeChanged (source: self)
        }
    }

    // The next four variables determine whether setting/querying should be done using utf8 or latin1
    // and whether the values should be set or queried using hex digits, rather than actual byte streams
    var xtermTitleSetUtf = false
    var xtermTitleSetHex = false
    var xtermTitleQueryUtf = false
    var xtermTitleQueryHex = false
    
    var conformance: TerminalConformance = .vt500
    
    /**
     * Returns true if we should respect the left/right margins, which is based on the originMode and marginMode setting
     */
    func usingMargins() ->Bool
    {
        return originMode && marginMode
    }
    
    /// Returns the terminal dimensions 1-based values
    public func getDims () -> (cols: Int,rows: Int)
    {
        return (cols, rows)
    }
    
    public init (delegate : TerminalDelegate, options: TerminalOptions = TerminalOptions.default)
    {
        installedColors = TermColor.defaultInstalledColors
        defaultAnsiColors = TermColor.setupDefaultAnsiColors (initialColors: installedColors)
        ansiColors = defaultAnsiColors
        tdel = delegate
        self.options = options
        // This duplicates the setup above, but
        parser = EscapeSequenceParser ()
        cc = CC(send8bit: false)
        configureParser (parser)
        setup ()
    }
    
    // Terminal has retain loops that work poorly in a retain counted setting
    // and we clear these in close
    public func close() {
        tdel = nil
        // a kitty animation timer that fires after this finds a stale serial
        kittyAnimationTimerSerial &+= 1
        buffers.close()
        parser.close()
        // it can hold a buffer that buffers no longer has, which still refers to this terminal
        lastBufferStorage = nil
    }
    
    /// Installs the new colors as the default colors and recomputes the
    /// current and ansi palette.   This will not change the UI layer, for that it is better
    /// to call the `installColors` method on `TerminalView`, which will
    /// both call this method, and update the display appropriately.
    ///
    /// - Parameter colors: this should be an array of 16 values that correspond to the 16 ANSI colors,
    /// if the array does not contain 16 elements, it will not do anything
    public func installPalette (colors: [TermColor])
    {
        if colors.count != 16 {
            return
        }
        installedColors = colors
        defaultAnsiColors = TermColor.setupDefaultAnsiColors (initialColors: installedColors)
        ansiColors = defaultAnsiColors
    }
    
    /**
     * Returns the active buffer (either the normal buffer or the alternative buffer)
     */
    var buffer: Buffer {
        get {
            buffers!.active
        }
    }

    /// Returns the CharData at the specified column and row, these are zero-based
    /// - Parameter col: column to retrieve, starts at 0
    /// - Parameter row: row to retrieve, starts at 0
    /// - Returns: nil if the col or row are out of bounds, or the CharData contained in that cell otherwise
    
    public func getCharData (col: Int, row: Int) -> CharData?
    {
        if row < 0 || row >= rows {
            return nil
        }
        if col < 0 || col >= cols {
            return nil
        }
        return buffer.lines [row + buffer.yDisp][col]
    }
    
    public func getScrollInvariantLine (row: Int) -> BufferLine? {
        if row < buffer.linesTop || row >= buffer.lines.count + buffer.linesTop {
            return nil
        }
        return buffer.lines [row-buffer.linesTop]
    }

    /// Returns the character at the specified column and row, these are zero-based
    /// - Parameter col: column to retrieve, starts at 0
    /// - Parameter row: row to retrieve, starts at 0
    /// - Returns: nil if the col or row are out of bounds, or the Character contained in that cell otherwise
    
    public func getCharacter (col: Int, row: Int) -> Character?
    {
        return getCharData(col: col, row: row)?.getCharacter(graphemes)
    }
    
    func setup (isReset: Bool = false)
    {
        // Sadly a duplicate of much of what lives in init() due to Swift not allowing me to
        // call this
        cols = max (options.cols, MINIMUM_COLS)
        rows = max (options.rows, MINIMUM_ROWS)
        if buffers != nil && isReset {
            buffers.resetNormal ()
            buffers.activateNormalBuffer(clearAlt: false)
            // the last print position refers to the replaced buffer, which holds this terminal;
            // the buffer is not closed, as something still drawing it would find no terminal
            lastBufferStorage = nil
        } else if buffers == nil {
            buffers = BufferSet(self)
        }
        cursorHidden = false
        
        // modes
        applicationKeypad = false
        applicationCursor = false
        originMode = false
        
        marginMode = false
        insertMode = false
        wraparound = true
        savedWraparound = wraparound
        bracketedPasteMode = false
        sendFocus = false
        pendingDesktopNotifications = [:]
        kittyKeyboardStackMain = [0]
        kittyKeyboardStackAlt = [0]
        modifyOtherKeys = 0

        // charset'
        charset = nil
        gcharset = 0
        gLevel = 0
        curAttr = CharData.defaultAttr
        
        mouseMode = .off
        
        buffer.scrollTop = 0
        buffer.scrollBottom = rows-1
        buffer.marginLeft = 0
        buffer.marginRight = cols-1
        
        cc.send8bit = false
        conformance = .vt500
        
        allow80To132 = false
        
        xtermTitleSetUtf = false
        xtermTitleQueryUtf = false
        
        xtermTitleSetHex = false
        xtermTitleQueryHex = false
        
        currentHyperlink = nil
        cursorBlink = false
        hostCurrentDirectory = nil
        lineFeedMode = options.convertEol
    }
    
    // DCS $ q Pt ST
    // DECRQSS (https://vt100.net/docs/vt510-rm/DECRQSS.html)
    //   Request Status String (DECRQSS), VT420 and up.
    // Response: DECRPSS (https://vt100.net/docs/vt510-rm/DECRPSS.html)
    class DECRQSS : DcsHandler {
        var data: [UInt8]
        var terminal: Terminal

        public init (terminal: Terminal)
        {
            self.terminal = terminal
            data = []
        }

        func hook (collect: cstring, parameters: [Int],  flag: UInt8)
        {
            data = []
        }
        
        func put (data : ArraySlice<UInt8>)
        {
            for x in data {
                self.data.append(x)
            }
        }
        
        func unhook ()
        {
            let newData = String (bytes: data, encoding: .ascii)
            var ok = 1 // 0 means the request is valid according to docs, but tests expect 0?
            var result: String
            switch (newData) {
            case "\"q": // DECCSA - Set Character Attribute
                result = "\"q"
            case "\"p": // DECSCL - conformance level
                result = "65;1\"p"
            case "r": // DECSTBM - the top and bottom margins
                result = "\(terminal.buffer.scrollTop + 1);\(terminal.buffer.scrollBottom + 1)r"
            case "m": // SGR - the set graphic rendition
                // TODO: report real settings instead of 0m
                result = terminal.curAttr.toSgr ()
            case "s": // DECSLRM - the current left and right margins
                result = "\(terminal.buffer.marginLeft+1);\(terminal.buffer.marginRight+1)s"
            case " q": // DECSCUSR - the set cursor style
                // TODO this should send a number for the current cursor style 2 for block, 4 for underline and 6 for bar
                let style = "2" // block
                result = "\(style) q"
            default:
                ok = 0 // this means the request is not valid, report that to the host.
                // invalid: DCS 0 $ r Pt ST (xterm)
                terminal.log ("Unknown DCS + \(newData ?? "")")
                // Do not report 'newData', because it can be exploited
                // see https://bugs.debian.org/cgi-bin/bugreport.cgi?bug=510030
                result = ""

            }
            terminal.sendResponse (terminal.cc.DCS, "\(ok)$r\(result)", terminal.cc.ST)
        }
    }

    // DCS + q Pt ST
    // XTGETTCAP - Request Termcap/Terminfo String (xterm)
    //   Pt is a ';'-separated list of capability names, each hex-encoded
    //   with two hex digits per character (e.g. "4D73" for "Ms").
    // Response, one DCS per requested capability:
    //   valid:   DCS 1 + r <hexname>=<hexvalue> ST
    //   invalid: DCS 0 + r <hexname> ST
    // Answering this (rather than leaving it unhandled) keeps the query payload
    // from spilling onto the screen and lets clients discover the capabilities
    // we support, notably "Ms" for OSC 52 clipboard access.
    class XTGETTCAP : DcsHandler {
        var data: [UInt8]
        var terminal: Terminal

        public init (terminal: Terminal)
        {
            self.terminal = terminal
            data = []
        }

        func hook (collect: cstring, parameters: [Int], flag: UInt8)
        {
            data = []
        }

        func put (data : ArraySlice<UInt8>)
        {
            self.data.append (contentsOf: data)
        }

        func unhook ()
        {
            for token in data.split (separator: UInt8 (ascii: ";")) {
                // the request contains the capability name as hex; keep the
                // original hex text for the reply and decode it to look up
                guard let hexName = String (bytes: token, encoding: .ascii),
                      let name = XTGETTCAP.decodeHex (token) else { continue }
                if let value = terminal.termcapValue (for: name) {
                    terminal.sendResponse (terminal.cc.DCS, "1+r\(hexName)=\(XTGETTCAP.encodeHex (value))", terminal.cc.ST)
                } else {
                    terminal.sendResponse (terminal.cc.DCS, "0+r\(hexName)", terminal.cc.ST)
                }
            }
            data = []
        }

        // decode an ASCII hex string ("4D73") into its raw bytes ("Ms")
        static func decodeHex (_ bytes: ArraySlice<UInt8>) -> [UInt8]?
        {
            guard bytes.count % 2 == 0 else { return nil }
            var result = [UInt8] ()
            var iterator = bytes.makeIterator ()
            while let hi = iterator.next (), let lo = iterator.next () {
                guard let h = hexValue (hi), let l = hexValue (lo) else { return nil }
                result.append ((h << 4) | l)
            }
            return result
        }

        // encode raw bytes as an uppercase ASCII hex string
        static func encodeHex (_ bytes: [UInt8]) -> String
        {
            let digits = Array ("0123456789ABCDEF".utf8)
            var out = [UInt8] ()
            for b in bytes {
                out.append (digits [Int (b >> 4)])
                out.append (digits [Int (b & 0xf)])
            }
            return String (bytes: out, encoding: .ascii) ?? ""
        }

        static func hexValue (_ c: UInt8) -> UInt8?
        {
            switch c {
            case 0x30...0x39: return c - 0x30
            case 0x41...0x46: return c - 0x41 + 10
            case 0x61...0x66: return c - 0x61 + 10
            default: return nil
            }
        }
    }

    // DCS = 1 s ST begins and DCS = 2 s ST ends a synchronized update: the
    // form of synchronized output that predates mode 2026 and that tmux up to
    // 3.3 emits around each of its redraws when it believes the terminal
    // supports it. Treating it as the mode 2026 switch means an erase and its
    // repaint inside one tmux update reach the screen together instead of as
    // separate frames. The sequence carries no payload.
    class SynchronizedUpdateDcs : DcsHandler {
        var terminal: Terminal

        public init (terminal: Terminal)
        {
            self.terminal = terminal
        }

        func hook (collect: cstring, parameters: [Int],  flag: UInt8)
        {
            switch parameters.first {
            case 1:
                terminal.synchronizedOutputMode = true
                terminal.tdel.synchronizedOutputModeChanged (source: terminal, enabled: true)
            case 2:
                terminal.synchronizedOutputMode = false
                terminal.tdel.synchronizedOutputModeChanged (source: terminal, enabled: false)
            default:
                break
            }
        }

        func put (data : ArraySlice<UInt8>)
        {
        }

        func unhook ()
        {
        }
    }

    // returns the raw terminfo/termcap value for capabilities we advertise via
    // XTGETTCAP (DCS + q), or nil for capabilities we do not report. names are
    // either the termcap 2-letter form (e.g. "Ms", "Co") or the extended
    // terminfo name clients query them by (e.g. "Sync").
    func termcapValue (for name: [UInt8]) -> [UInt8]?
    {
        switch String (bytes: name, encoding: .ascii) {
        case "Co", "colors":
            return Array ("256".utf8)
        case "Ms":
            // OSC 52 set-selection format string: \E]52;%p1%s;%p2%s\007
            // we support OSC 52 copy (see oscClipboard)
            return [0x1b] + Array ("]52;%p1%s;%p2%s".utf8) + [0x07]
        case "Sync":
            // synchronized output, called with p1=1 to begin a frame and p1=2 to end it,
            // emitting \E[?2026h and \E[?2026l respectively. tmux reads this to decide
            // whether it may wrap its own flushes in synchronized-output markers; without
            // it tmux assumes we cannot and we end up painting every intermediate frame.
            return [0x1b] + Array ("[?2026%?%p1%{1}%-%tl%eh%;".utf8)
        default:
            return nil
        }
    }

    public var tmuxCommandMode: Bool {
        return parser.tmuxCommandMode
    }

    /// clears tmux command mode state on the parser so the terminal
    /// returns to normal operation (used when disconnecting from a
    /// control mode session before reconnecting in normal mode)
    public func exitTmuxCommandMode() {
        parser.tmuxCommandMode = false
        parser.tmuxBlockIdentifier = nil
        parser.tmuxBlockContent.removeAll()
        tmuxCaptureRemaining = 0
        tmuxCaptureExpected = false
        tmuxResizePending = 0
        // a kitty transmission from a pane cannot continue in the plain stream
        abandonKittyGraphicsTransmission ()
    }

    /// Non-nil when the parser is inside a %begin/%end block
    public var tmuxBlockIdentifier: String? {
        return parser.tmuxBlockIdentifier
    }

    /// Counts remaining capture-pane blocks to process (3=scrollback, 2=saved normal, 1=visible).
    /// Set to 3 before sending the three capture-pane commands. SFCURSOR resets it to 0.
    public var tmuxCaptureRemaining = 0
    /// Whether we need to clear scrollback + home cursor before the first rendered capture phase
    public var tmuxCaptureNeedsClear = false
    /// Set to true before sending SFSTATE + capture-pane commands together;
    /// SFSTATE only arms captureRemaining when this is true, preventing
    /// standalone state queries from suppressing %output
    public var tmuxCaptureExpected = false
    /// Current pane id reported by tmux (e.g. "%9"); read from SFSTATE.
    /// Used for targeted refresh-client -A '<pane>:continue' commands when
    /// the client is running under tmux pause-after, and to route %output
    /// so only the active pane draws into the buffer.
    public var currentTmuxPaneId: String? = nil {
        didSet {
            // the next %output comes from another pane, which must not continue the
            // previous pane's kitty transmission or an apc the parser is collecting
            if oldValue != currentTmuxPaneId {
                abandonKittyGraphicsTransmission ()
                // pane ids are unique per server, so the images and virtual placements
                // belong to another pane; a capture replay in flight when the pane
                // changes, which skips the reset, must not resolve the new pane's
                // placeholders to them
                if oldValue != nil {
                    clearAllKittyImages ()
                }
                // program status belongs to the pane that reported it, so another pane
                // starts without any. Coming back to the same pane after control mode
                // (re)started can find its programs done or gone, which nothing replays,
                // so only their results are kept
                if let pane = currentTmuxPaneId {
                    // its output is parsed in full from now on
                    tmuxBackgroundPaneTails[pane] = nil
                    if let reporting = programStatusPaneId, reporting != pane {
                        clearProgramStatus ()
                    } else {
                        programStatusProcessExited ()
                    }
                    programStatusPaneId = pane
                }
                tmuxDelegate?.tmuxCurrentPaneChanged(source: self, paneId: currentTmuxPaneId)
            }
        }
    }
    /// Session id ("$1") of the session this control client is attached to,
    /// from %session-changed. A control client receives notifications about
    /// every session on the server; this is used to ignore the others.
    public var currentTmuxSessionId: String? = nil
    /// Window id ("@1") of our session's current window, from an own-session
    /// %session-window-changed or SFSTATE. Used to ignore %window-pane-changed
    /// for windows that are not the one being displayed.
    public var currentTmuxWindowId: String? = nil

    /// set hostCurrentDirectory from a tmux `pane_current_path` push
    /// subscription and notify the delegate. public wrapper around the
    /// private setter so ShellFish's tmux subscription handler can use it.
    public func updateHostCurrentDirectoryFromTmux(_ path: String) {
        hostCurrentDirectory = path.isEmpty ? nil : path
        tdel.hostCurrentDirectoryUpdated(source: self)
    }
    /// Number of pending tmux commands whose %end we're waiting for before
    /// sending capture-pane. Set when refresh-client -C is sent; decremented
    /// on each empty %end block. When it reaches 0, the delegate is notified
    /// that the resize round-trip is complete and captures can be sent.
    public var tmuxResizePending = 0
    /// Alternate mode flag from most recent SFSTATE, used by capture handler
    public var tmuxStateAlternateOn = false
    /// History size from most recent SFSTATE, used by capture handler
    public var tmuxStateHistorySize = 0
    
    /// decodes tmux octal-escaped bytes (\xxx) from raw notification params
    private func tmuxDecodeOctal(_ data: ArraySlice<UInt8>) -> [UInt8] {
        var result = [UInt8]()
        var index = data.startIndex
        let endIndex = data.endIndex
        while index < endIndex {
            let c = data[index]
            if c == 92 && index + 3 < endIndex,
               let x = data[index+1].digit,
               let y = data[index+2].digit,
               let z = data[index+3].digit {
                result.append(UInt8(clamping: x * 64 + y * 8 + z))
                index += 4
                continue
            }
            result.append(c)
            index += 1
        }
        return result
    }

    /// handles tmux %error block content
    func tmuxCommandError(_ content: ArraySlice<UInt8>) {
#if DEBUG
        if let msg = String(data: Data(content), encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) {
            print("tmux: command error: \(msg)")
        }
#endif
        // keep capture phase counter in sync when a capture command fails
        if tmuxCaptureRemaining > 0 {
            tmuxCaptureRemaining -= 1
        }
    }

    /// handles all tmux notifications; name is without % prefix, params are raw bytes
    // set while bytes a pane produced are parsed; a DCS 1000p there was printed by a
    // program in the pane, like a nested tmux -CC, and not tmux starting control mode
    var parsingTmuxPaneContent = false

    func parseTmuxPaneContent(_ data: ArraySlice<UInt8>) {
        let outer = parsingTmuxPaneContent
        parsingTmuxPaneContent = true
        defer { parsingTmuxPaneContent = outer }
        let _ = parser.parse2(data: data)
    }

    func tmuxNotification(_ name: String, _ params: ArraySlice<UInt8>) {
        switch name {
        case "output":
            // format: paneId encodedData
            guard let spaceIdx = params.firstIndex(of: 32) else { return }
            let paneId = String(data: Data(params[params.startIndex..<spaceIdx]), encoding: .utf8)
#if DEBUG
            print("tmux: %output pane=\(paneId ?? "?") bytes=\(params.endIndex - spaceIdx - 1) captureRemaining=\(tmuxCaptureRemaining)")
#endif
            // a control client receives %output for every pane in the session;
            // only the active pane may draw into the shared buffer, otherwise
            // background windows bleed into the visible terminal and can break
            // escape sequences apart mid-parse
            if let current = currentTmuxPaneId, let paneId = paneId, paneId != current {
#if DEBUG
                print("tmux: %output dropped (pane \(paneId) is not active pane \(current))")
#endif
                // its program status and agent hooks still count
                scanBackgroundPaneOutput(paneId: paneId, encoded: params[(spaceIdx + 1)...], decode: tmuxDecodeOctal)
                break
            }
            // suppress %output while capture-pane responses are pending;
            // the captures will provide the full pane content and any
            // %output arriving during the transition would write stale
            // data from the old pane into the freshly-cleared buffer
            if tmuxCaptureRemaining > 0 {
#if DEBUG
                print("tmux: %output suppressed (capture in progress)")
#endif
                break
            }
            var decoded = tmuxDecodeOctal(params[(spaceIdx + 1)...])
            decoded.replace("\u{1b}Ptmux;\u{1b}\u{1b}", "\u{1b}")
            if !decoded.isEmpty {
                parseTmuxPaneContent(decoded[...])
            }
            tmuxDelegate?.tmuxPaneOutput(source: self)

        case "extended-output":
            // format: paneId ageMs : encodedData
            // tmux sends this (instead of %output) for clients with the
            // pause-after flag, so the client can see how long data sat
            // queued before being delivered. we treat it identically to
            // %output; the age field is informational only.
            guard let firstSpace = params.firstIndex(of: 32) else { return }
            let afterPane = params.index(after: firstSpace)
            guard let secondSpace = params[afterPane...].firstIndex(of: 32) else { return }
            // expect ": " after the age; skip it
            let afterAge = params.index(after: secondSpace)
            guard afterAge < params.endIndex, params[afterAge] == UInt8(ascii: ":") else { return }
            let afterColon = params.index(after: afterAge)
            // data starts after the space that follows the colon (if any)
            let dataStart = (afterColon < params.endIndex && params[afterColon] == 32)
                ? params.index(after: afterColon) : afterColon
            let extPaneId = String(data: Data(params[params.startIndex..<firstSpace]), encoding: .utf8)
#if DEBUG
            let age = String(data: Data(params[afterPane..<secondSpace]), encoding: .utf8) ?? "?"
            print("tmux: %extended-output pane=\(extPaneId ?? "?") ageMs=\(age) bytes=\(params.endIndex - dataStart) captureRemaining=\(tmuxCaptureRemaining)")
#endif
            // same active-pane routing as %output above
            if let current = currentTmuxPaneId, let extPaneId = extPaneId, extPaneId != current {
#if DEBUG
                print("tmux: %extended-output dropped (pane \(extPaneId) is not active pane \(current))")
#endif
                scanBackgroundPaneOutput(paneId: extPaneId, encoded: params[dataStart...], decode: tmuxDecodeOctal)
                break
            }
            if tmuxCaptureRemaining > 0 {
#if DEBUG
                print("tmux: %extended-output suppressed (capture in progress)")
#endif
                break
            }
            var extDecoded = tmuxDecodeOctal(params[dataStart...])
            extDecoded.replace("\u{1b}Ptmux;\u{1b}\u{1b}", "\u{1b}")
            if !extDecoded.isEmpty {
                parseTmuxPaneContent(extDecoded[...])
            }
            tmuxDelegate?.tmuxPaneOutput(source: self)

        case "window-close", "unlinked-window-close":
            // format: windowId
            let windowBytes = params.prefix(while: { $0 != 10 && $0 != 13 && $0 != 32 })
            if let windowId = String(data: Data(windowBytes), encoding: .utf8), !windowId.isEmpty {
                tmuxDelegate?.tmuxWindowClosed(source: self, windowId: windowId)
            }

        case "window-renamed":
            // format: windowId name
            guard let spaceIdx = params.firstIndex(of: 32) else { return }
            let windowId = String(data: Data(params[params.startIndex..<spaceIdx]), encoding: .utf8) ?? ""
            let titleBytes = tmuxDecodeOctal(params[(spaceIdx + 1)...])
            if let title = String(data: Data(titleBytes), encoding: .utf8) {
                setTitle(text: title)
#if DEBUG
                print("tmux: %window-renamed window=\(windowId) title=\(title)")
#endif
                tmuxDelegate?.tmuxWindowRenamed(source: self, windowId: windowId, name: title)
            }

        case "session-changed":
            // format: sessionId sessionName
            guard let spaceIdx = params.firstIndex(of: 32) else { return }
            let sessionId = String(data: Data(params[params.startIndex..<spaceIdx]), encoding: .utf8) ?? ""
            let nameBytes = tmuxDecodeOctal(params[(spaceIdx + 1)...])
            let sessionName = String(data: Data(nameBytes), encoding: .utf8) ?? ""
#if DEBUG
            print("tmux: %session-changed id=\(sessionId) name=\(sessionName)")
#endif
            currentTmuxSessionId = sessionId.isEmpty ? nil : sessionId
            // window tracking belongs to the previous session; the next
            // SFSTATE or own-session %session-window-changed re-establishes it
            currentTmuxWindowId = nil
            tmuxDelegate?.tmuxSessionChanged(source: self, sessionId: sessionId, sessionName: sessionName)

        case "exit":
#if DEBUG
            print("tmux: %exit received")
#endif
            parser.tmuxCommandMode = false
            // a kitty transmission from a pane cannot continue in the plain stream
            abandonKittyGraphicsTransmission ()
            // program status was reported by programs in tmux panes, not the shell we return to
            clearProgramStatus ()
            programStatusPaneId = nil
            tmuxBackgroundPaneTails.removeAll ()
            tmuxDelegate?.tmuxModeEnded(source: self)

        case "alert-bell":
            tdel.bell(source: self)

        case "layout-change":
            // format: window-id layout visible-layout zoomed-flag
            // layout: <checksum>,<cols>x<rows>,<x>,<y>,<pane-id-or-subtree>
            // we need the outer cols x rows — the "effective" window
            // size tmux has resolved (smallest of all attached clients) —
            // plus a quick "has splits" check derived from the layout syntax.
            guard let line = String(data: Data(params), encoding: .utf8) else { break }
            let fields = line.split(separator: " ", maxSplits: 3, omittingEmptySubsequences: false).map { String($0) }
            guard fields.count >= 2 else { break }
            let windowId = fields[0]
            let layout = fields[1]
            // skip leading checksum + comma, then parse `<cols>x<rows>`
            let parts = layout.split(separator: ",")
            guard parts.count >= 2 else { break }
            let dims = parts[1].split(separator: "x")
            guard dims.count == 2,
                  let cols = Int(dims[0]),
                  let rows = Int(dims[1]) else { break }
            // split containers: `{` horizontal, `[` vertical; absence means a single pane
            let hasSplits = layout.contains("{") || layout.contains("[")
#if DEBUG
            print("tmux: %layout-change window=\(windowId) effective=\(cols)x\(rows) hasSplits=\(hasSplits)")
#endif
            tmuxDelegate?.tmuxLayoutChanged(source: self, windowId: windowId, cols: cols, rows: rows, hasSplits: hasSplits)

        case "session-window-changed":
            // format: sessionId windowId — our session's current window
            // changed server-side, e.g. via the tmux prefix key typed into
            // the pane. tmux sends this for EVERY session on the server, so
            // changes in other sessions (agents churning windows in the
            // background) must be ignored or the visible terminal would be
            // reset and recaptured over and over.
            guard let spaceIdx = params.firstIndex(of: 32) else { break }
            let changedSession = String(data: Data(params[params.startIndex..<spaceIdx]), encoding: .utf8) ?? ""
            let windowBytes = params[(spaceIdx + 1)...].prefix(while: { $0 != 10 && $0 != 13 })
            let changedWindow = String(data: Data(windowBytes), encoding: .utf8) ?? ""
            guard let ourSession = currentTmuxSessionId, changedSession == ourSession else {
#if DEBUG
                print("tmux: %session-window-changed ignored (session \(changedSession) is not ours \(currentTmuxSessionId ?? "unknown"))")
#endif
                break
            }
#if DEBUG
            print("tmux: %session-window-changed window=\(changedWindow)")
#endif
            currentTmuxWindowId = changedWindow.isEmpty ? nil : changedWindow
            tmuxDelegate?.tmuxActiveWindowChanged(source: self)

        case "window-pane-changed":
            // format: windowId paneId — sent for any window on the server;
            // only a pane change in OUR current window may update the active
            // pane, otherwise background splits would silence the visible
            // pane by stealing the %output routing.
            guard let spaceIdx = params.firstIndex(of: 32) else { break }
            let changedWindow = String(data: Data(params[params.startIndex..<spaceIdx]), encoding: .utf8) ?? ""
            let paneBytes = params[(spaceIdx + 1)...].prefix(while: { $0 != 10 && $0 != 13 })
            let changedPane = String(data: Data(paneBytes), encoding: .utf8) ?? ""
            guard let ourWindow = currentTmuxWindowId, changedWindow == ourWindow,
                  changedPane.hasPrefix("%") else {
#if DEBUG
                print("tmux: %window-pane-changed ignored (window \(changedWindow) is not ours \(currentTmuxWindowId ?? "unknown"))")
#endif
                break
            }
#if DEBUG
            print("tmux: %window-pane-changed — active pane now \(changedPane)")
#endif
            currentTmuxPaneId = changedPane
            tmuxDelegate?.tmuxActiveWindowChanged(source: self)

        case "subscription-changed":
            // format: id session window index pane : value
            // (where `-` is used for fields that don't apply, e.g. session-scoped subs)
            guard let line = String(data: Data(params), encoding: .utf8) else { break }
            // split on " : " (first occurrence) to separate the header from the value;
            // the value itself may contain colons and whitespace
            let sep = " : "
            guard let sepRange = line.range(of: sep) else { break }
            let header = line[..<sepRange.lowerBound]
            let value = String(line[sepRange.upperBound...])
            let headerFields = header.split(separator: " ", maxSplits: 4, omittingEmptySubsequences: false).map { String($0) }
            guard headerFields.count == 5 else { break }
            let id = headerFields[0]
            let sessionId = headerFields[1]
            let windowId = headerFields[2]
            let paneId = headerFields[4]
#if DEBUG
            print("tmux: %subscription-changed id=\(id) session=\(sessionId) window=\(windowId) pane=\(paneId) value=\(value)")
#endif
            tmuxDelegate?.tmuxSubscriptionChanged(source: self, id: id, sessionId: sessionId, windowId: windowId, paneId: paneId, value: value)

        default:
#if DEBUG
            if let line = String(data: Data(params), encoding: .utf8) {
                print("tmux: %\(name) \(line)")
            }
#endif
            break
        }
    }

    // Configures the EscapeSequenceParser
    func configureParser (_ parser: EscapeSequenceParser)
    {
        parser.csiHandlerFallback = { (pars: [Int], collect: cstring, code: UInt8) -> () in
            let ch = Character(UnicodeScalar(code))
            self.log ("Unknown CSI Code (collect=\(collect) code=\(ch) pars=\(pars))")
        }
        parser.escHandlerFallback = { (txt: cstring, flag: UInt8) in
            self.log ("Unknown ESC Code: ESC + \(Character(Unicode.Scalar (flag))) txt=\(txt)")
        }
        parser.executeHandlerFallback = {
            self.log ("Unknown EXECUTE code")
        }
        parser.oscHandlerFallback = { (code: Int, content: ArraySlice<UInt8>) in
            self.log ("Unknown OSC code: \(code)")
        }
        parser.printHandler = handlePrint
        parser.printStateReset = printStateReset
        
        // CSI handler
        parser.csiHandlers [UInt8 (ascii: "@")] = cmdInsertChars
        parser.csiHandlers [UInt8 (ascii: "A")] = cmdCursorUp
        parser.csiHandlers [UInt8 (ascii: "B")] = cmdCursorDown
        parser.csiHandlers [UInt8 (ascii: "C")] = cmdCursorForward
        parser.csiHandlers [UInt8 (ascii: "D")] = cmdCursorBackward
        parser.csiHandlers [UInt8 (ascii: "E")] = cmdCursorNextLine
        parser.csiHandlers [UInt8 (ascii: "F")] = cmdCursorPrecedingLine
        parser.csiHandlers [UInt8 (ascii: "G")] = cmdCursorCharAbsolute
        parser.csiHandlers [UInt8 (ascii: "H")] = cmdCursorPosition
        parser.csiHandlers [UInt8 (ascii: "I")] = cmdCursorForwardTab
        parser.csiHandlers [UInt8 (ascii: "J")] = cmdEraseInDisplay
        parser.csiHandlers [UInt8 (ascii: "K")] = cmdEraseInLine
        parser.csiHandlers [UInt8 (ascii: "L")] = cmdInsertLines
        parser.csiHandlers [UInt8 (ascii: "M")] = cmdDeleteLines
        parser.csiHandlers [UInt8 (ascii: "P")] = cmdDeleteChars
        parser.csiHandlers [UInt8 (ascii: "S")] = cmdScrollUp
        parser.csiHandlers [UInt8 (ascii: "T")] = csiT
        parser.csiHandlers [UInt8 (ascii: "X")] = cmdEraseChars
        parser.csiHandlers [UInt8 (ascii: "Z")] = cmdCursorBackwardTab
        parser.csiHandlers [UInt8 (ascii: "`")] = cmdCharPosAbsolute
        parser.csiHandlers [UInt8 (ascii: "a")] = cmdHPositionRelative
        parser.csiHandlers [UInt8 (ascii: "b")] = cmdRepeatPrecedingCharacter
        parser.csiHandlers [UInt8 (ascii: "c")] = cmdSendDeviceAttributes
        parser.csiHandlers [UInt8 (ascii: "d")] = cmdLinePosAbsolute
        parser.csiHandlers [UInt8 (ascii: "e")] = cmdVPositionRelative
        parser.csiHandlers [UInt8 (ascii: "f")] = cmdHVPosition
        parser.csiHandlers [UInt8 (ascii: "g")] = cmdTabClear
        parser.csiHandlers [UInt8 (ascii: "h")] = cmdSetMode
        parser.csiHandlers [UInt8 (ascii: "l")] = cmdResetMode
        parser.csiHandlers [UInt8 (ascii: "m")] = cmdCharAttributes
        parser.csiHandlers [UInt8 (ascii: "n")] = cmdDeviceStatus
        parser.csiHandlers [UInt8 (ascii: "p")] = csiPHandler
        parser.csiHandlers [UInt8 (ascii: "q")] = csiQ
        parser.csiHandlers [UInt8 (ascii: "r")] = cmdSetScrollRegion
        parser.csiHandlers [UInt8 (ascii: "s")] = { args, cstring in
            // xterm's XTSAVE (CSI ? Pm s) is neither DECSLRM nor SCOSC and
            // must not clobber the saved cursor position a later CSI u restores
            if cstring != [] {
                return
            }
            // "CSI s" is overloaded, can mean save cursor, but also set the margins with DECSLRM
            if self.marginMode {
                self.cmdSetMargins (args, cstring)
            } else {
                self.cmdSaveCursor (args, cstring)
            }
        }
        parser.csiHandlers [UInt8 (ascii: "t")] = csit
        parser.csiHandlers [UInt8 (ascii: "u")] = cmdRestoreCursor
        parser.csiHandlers [UInt8 (ascii: "v")] = csiCopyRectangularArea
        parser.csiHandlers [UInt8 (ascii: "x")] = csiX                    /* x DECFRA - could be overloaded */
        parser.csiHandlers [UInt8 (ascii: "y")] = cmdDECRQCRA             /* y - Checksum Region */
        parser.csiHandlers [UInt8 (ascii: "z")] = csiZ /* DECERA */
        parser.csiHandlers [UInt8 (ascii: "{")] = csiOpenBrace
        parser.csiHandlers [UInt8 (ascii: "}")] = csiCloseBrace
        parser.csiHandlers [UInt8 (ascii: "~")] = cmdDeleteColumns

        parser.executeHandlers [5]  = {
            let answerback = self.tdel.enquire(source: self);
            if !answerback.isEmpty {
                self.sendResponse([UInt8](answerback.utf8))
            }
        }
        parser.executeHandlers [7]  = { self.tdel.bell (source: self) }
        parser.executeHandlers [10] = cmdLineFeed
        parser.executeHandlers [11] = cmdLineFeedBasic   // VT Vertical Tab - ignores auto-new-line behavior in ConvertEOL
        parser.executeHandlers [12] = cmdLineFeedBasic
        parser.executeHandlers [13] = cmdCarriageReturn
        parser.executeHandlers [8]  = cmdBackspace
        parser.executeHandlers [9]  = cmdTab
        parser.executeHandlers [14] = cmdShiftOut
        parser.executeHandlers [15] = cmdShiftIn
        
        parser.executeHandlers [0x84] = cmdIndex
        parser.executeHandlers [0x85] = cmdNextLine
        parser.executeHandlers [0x88] = cmdTabSet

        //
        // OSC handler
        //
        //   0 - icon name + title
        parser.oscHandlers [0] = { data in self.setTitle(text: String (bytes: data, encoding: .utf8) ?? "")}
        //   1 - icon name
        parser.oscHandlers [1] = { data in self.setIconTitle(text: String (bytes: data, encoding: .utf8) ?? "") }
        //   2 - title
        parser.oscHandlers [2] = { data in self.setTitle(text: String (bytes: data, encoding: .utf8) ?? "")}
        // screen/tmux ESC k <title> ST
        parser.screenTitleHandler = { data in self.setTitle(text: String (bytes: data, encoding: .utf8) ?? "")}
        //   3 - set property X in the form "prop=value"
        //   4 - Change Color Number()
        parser.oscHandlers [4] = oscChangeOrQueryColorIndex
        
        //   5 - Change Special Color Number
        //   6 - Enable/disable Special Color Number c

        //   6 - current document:
        parser.oscHandlers [6] = oscSetCurrentDocument

        //   7 - current directory? (not in xterm spec, see https://gitlab.com/gnachman/iterm2/issues/3939)
        parser.oscHandlers [7] = oscSetCurrentDirectory
        
        parser.oscHandlers [8] = oscHyperlink
        // 9;4 - Progress reporting and 9;9 - current directory (ConEmu/Windows Terminal)
        parser.oscHandlers [9] = oscConEmu
        //  10 - Change VT100 text foreground color to Pt.
        parser.oscHandlers [10] = oscSetTextForeground
        //  11 - Change VT100 text background color to Pt.
        parser.oscHandlers [11] = oscSetTextBackground
        //  12 - Change text cursor color to Pt.
        parser.oscHandlers [12] = oscSetCursorColor
        //  13 - Change mouse foreground color to Pt.
        //  14 - Change mouse background color to Pt.
        //  15 - Change Tektronix foreground color to Pt.
        //  16 - Change Tektronix background color to Pt.
        //  17 - Change highlight background color to Pt.
        //  18 - Change Tektronix cursor color to Pt.
        //  19 - Change highlight foreground color to Pt.
        //  46 - Change Log File to Pt.
        //  50 - Set Font to Pt.
        //  51 - reserved for Emacs shell.
        //  52 - Clipboard operations
        parser.oscHandlers [52] = oscClipboard
        // 104 ; c - Reset Color Number c.
        parser.oscHandlers [104] = oscResetColor
        
        // 105 ; c - Reset Special Color Number c.
        // 106 ; c; f - Enable/disable Special Color Number c.
        // 110 - Reset VT100 text foreground color.
        // 111 - Reset VT100 text background color.
        // 112 - Reset text cursor color.
        // 113 - Reset mouse foreground color.
        // 114 - Reset mouse background color.
        // 115 - Reset Tektronix foreground color.
        // 116 - Reset Tektronix background color.
        
        parser.oscHandlers [99] = oscDesktopNotification
        // 133 - shell integration marks, where a new prompt ends working program status
        parser.oscHandlers [133] = oscSemanticPrompt
        parser.oscHandlers [777] = oscNotification
        parser.oscHandlers [1337] = osciTerm2
        // 7501 - program status
        parser.oscHandlers [7501] = oscProgramStatus

        // APC G is the kitty graphics protocol; other APC strings are ignored
        parser.apcHandler = { command, content in
            if command == UInt8 (ascii: "G") {
                self.handleKittyGraphics (content)
            }
        }

        //
        // ESC handlers
        //
        parser.setEscHandler("6", { collect, flags in self.columnIndex (back: true) })
        parser.setEscHandler ("7",  { collect, flag in self.cmdSaveCursor ([], []) })
        parser.setEscHandler ("8",  { collect, flag in self.cmdRestoreCursor ([], []) })
        parser.setEscHandler ("9",  { collect, flag in self.columnIndex(back: false) })
        parser.setEscHandler ("D",  { collect, flag in self.cmdIndex() })
        parser.setEscHandler ("E",  { collect, flag in self.cmdNextLine () })
        parser.setEscHandler ("H",  { collect, flag in self.cmdTabSet ()})
        parser.setEscHandler ("M",  { collect, flag in self.reverseIndex() })
        parser.setEscHandler ("=",  { collect, flags in self.cmdKeypadApplicationMode ()})
        parser.setEscHandler (">",  { collect, flags in self.cmdKeypadNumericMode ()})
        parser.setEscHandler ("c",  { collect, flags in self.cmdReset () })
        parser.setEscHandler ("n",  { collect, flag in self.setgLevel (2) })
        parser.setEscHandler ("o",  { collect, flag in self.setgLevel (3) })
        parser.setEscHandler ("|",  { collect, flag in self.setgLevel (3) })
        parser.setEscHandler ("}",  { collect, flag in self.setgLevel (2) })
        parser.setEscHandler ("~",  { collect, flag in self.setgLevel (1) })
        parser.setEscHandler ("%@", { collect, flag in self.cmdSelectDefaultCharset () })
        parser.setEscHandler ("%G", { collect, flag in self.cmdSelectDefaultCharset () })
        parser.setEscHandler ("#8", { collect, flag in self.cmdScreenAlignmentPattern () })
        parser.setEscHandler (" G") { collect, flags in self.cmdSet8BitControls () }
        parser.setEscHandler (" F") { collect, flags in self.cmdSet7BitControls () }        
        
        objc_sync_enter(CharSets.allLocker)
        let keys = CharSets.all.keys
        objc_sync_exit(CharSets.allLocker)

        for bflag in keys {
            let flag = String (UnicodeScalar (bflag))
            
            parser.setEscHandler ("(" + flag, { code, f in self.selectCharset ([UInt8 (ascii: "(")] + [f]) })
            parser.setEscHandler (")" + flag, { code, f in self.selectCharset ([UInt8 (ascii: ")")] + [f]) })
            parser.setEscHandler ("*" + flag, { code, f in self.selectCharset ([UInt8 (ascii: "*")] + [f]) })
            parser.setEscHandler ("+" + flag, { code, f in self.selectCharset ([UInt8 (ascii: "+")] + [f]) })
            parser.setEscHandler ("-" + flag, { code, f in self.selectCharset ([UInt8 (ascii: "-")] + [f]) })
            parser.setEscHandler ("." + flag, { code, f in self.selectCharset ([UInt8 (ascii: ".")] + [f]) })
            parser.setEscHandler ("/" + flag, { code, f in self.selectCharset ([UInt8 (ascii: "/")] + [f]) })
        }

        // Error handler
        parser.errorHandler = { state in
            self.log ("Parsing error, state: \(state)")
            return state
        }

        // DCS Handler
        parser.setDcsHandler ("$q", DECRQSS (terminal: self))
        parser.setDcsHandler ("q", SixelDcsHandler (terminal: self))
        parser.setDcsHandler ("+q", XTGETTCAP (terminal: self))
        parser.setDcsHandler ("=s", SynchronizedUpdateDcs (terminal: self))
        parser.dscHandlerFallback = { [weak self, weak parser] code, parameters in
            if let parser = parser {
                let character = Character(UnicodeScalar(code))
                if character == "p" && parameters == [1000] && self?.parsingTmuxPaneContent != true {
                    parser.tmuxCommandMode = true
                    if let self = self {
                        // ids left over from a previous control mode session
                        // must not filter the new session's output
                        self.currentTmuxPaneId = nil
                        self.currentTmuxSessionId = nil
                        self.currentTmuxWindowId = nil
                        self.tmuxBackgroundPaneTails.removeAll ()
                        self.tmuxDelegate?.tmuxModeStarted(source: self)
                    }
                }
            }
        }
        
        // tmux command mode handlers
        parser.tmuxNotificationHandler = { [weak self] name, params in
            self?.tmuxNotification(name, params)
        }
        parser.tmuxCommandErrorHandler = { [weak self] content in
            self?.tmuxCommandError(content)
        }
        parser.tmuxBlockContentHandler = { [weak self] bytes in
            guard let self = self else { return false }

            // track pending resize commands; when all have completed
            // (their %end arrived), notify delegate that captures can be sent
            if self.tmuxResizePending > 0 {
                self.tmuxResizePending -= 1
#if DEBUG
                print("tmux: resize pending \(self.tmuxResizePending + 1)→\(self.tmuxResizePending)")
#endif
                if self.tmuxResizePending == 0 {
                    self.tmuxDelegate?.tmuxResizeCompleted(source: self)
                }
            }

            // intercept SFSTATE: pane state query response
            if bytes.hasPrefix("SFSTATE:") {
                self.processSFSTATE(bytes)
                return true
            }
            // intercept SFCURSOR: cursor position response
            if bytes.hasPrefix("SFCURSOR:") {
                let payload = bytes.dropFirst(9)
                let trimmed = payload.prefix(while: { $0 != 10 && $0 != 13 })
                if let str = String(data: Data(trimmed), encoding: .utf8) {
                    let parts = str.split(separator: ":")
                    if parts.count == 2, let cx = Int(parts[0]), let cy = Int(parts[1]) {
                        // the reply is remote input; the Buffer.x setter aborts on a negative column
                        self.buffer.x = max(0, min(cx, self.cols - 1))
                        self.buffer.y = max(0, min(cy, self.rows - 1))
                        self.tmuxCaptureRemaining = 0
                        self.tmuxCaptureNeedsClear = false
                        // reset curAttr so capture-pane SGR state doesn't leak
                        self.curAttr = CharData.defaultAttr
                        // signal that buffer content is ready for display
                        self.tdel.bufferActivated(source: self)
#if DEBUG
                        print("tmux: restored cursor=(\(self.buffer.x),\(self.buffer.y)) captureRemaining=0")
#endif
                    }
                }
                return true
            }
            // intercept capture-pane content: three-phase rendering
            // phase 3→2: scrollback, phase 2→1: saved normal, phase 1→0: visible
            if self.tmuxCaptureRemaining > 0 {
                let phase = self.tmuxCaptureRemaining
                self.tmuxCaptureRemaining -= 1
                self.prepareForTmuxCapturePaneReplay()

                // strip trailing CR/LF to avoid scrolling past the last row
                var trimmed = bytes
                while let last = trimmed.last, last == 10 || last == 13 {
                    trimmed = trimmed.dropLast()
                }
#if DEBUG
                print("tmux: capture phase \(phase)→\(phase-1) \(bytes.count) bytes (\(trimmed.count) trimmed) alt=\(self.tmuxStateAlternateOn) hsize=\(self.tmuxStateHistorySize) needsClear=\(self.tmuxCaptureNeedsClear) yBase=\(self.buffer.yBase) rows=\(self.rows)")
                // log non-blank lines in visible area to detect stale content
                var nonBlankCount = 0
                for row in 0..<self.rows {
                    let line = self.buffer.lines[self.buffer.yBase + row]
                    if line.hasAnyContent() {
                        nonBlankCount += 1
                    }
                }
                print("tmux: capture phase \(phase) pre-render: \(nonBlankCount)/\(self.rows) non-blank visible lines")
#endif
                switch phase {
                case 3: // scrollback (capture-pane -peN -S - -E -1)
                    if self.tmuxStateHistorySize > 0 {
                        // clear buffer so scrollback starts clean
                        self.buffer.clear()
                        self.buffer.fillViewportRows()
                        self.tmuxCaptureNeedsClear = false
                        if !trimmed.isEmpty {
                            self.parseTmuxPaneContent(trimmed)
                            // push rendered scrollback into history so it doesn't
                            // occupy the visible area when phase 1 renders
                            let scrollbackRows = self.buffer.x > 0
                                ? self.buffer.y + 1 : max(self.buffer.y, 0)
                            if scrollbackRows > 0 {
                                let blank = self.buffer.getBlankLine(
                                    attribute: CharData.defaultAttr)
                                // a full scrollback drops its oldest line on each
                                // push instead of growing, so the viewport only
                                // moves down by the lines actually added
                                let linesBefore = self.buffer.lines.count
                                for _ in 0..<scrollbackRows {
                                    self.buffer.lines.push(BufferLine(from: blank))
                                }
                                let added = self.buffer.lines.count - linesBefore
                                self.buffer.yBase += added
                                self.buffer.yDisp += added
                                self.buffer.x = 0
                                self.buffer.y = 0
                            }
                        }
                    }
                    // when history_size==0 this captures one garbage line — skip it

                case 2: // saved normal visible (capture-pane -apeNq)
                    if self.tmuxStateAlternateOn && !trimmed.isEmpty {
                        if self.tmuxCaptureNeedsClear {
                            self.buffer.clear()
                            self.buffer.fillViewportRows()
                            self.tmuxCaptureNeedsClear = false
                        }
                        self.parseTmuxPaneContent(trimmed)
                    }
                    // when not in alt mode, -apeNq returns empty — skip

                case 1: // visible content (capture-pane -peN)
                    if self.tmuxStateAlternateOn {
                        // switch to alt buffer and render alt content; the pane's alternate
                        // screen kitty images and virtual placements stay for the replayed
                        // placeholders, while placements anchored to the wiped lines go
                        self.buffers!.activateAltBuffer(fillAttr: nil, clearKittyImages: false)
                        self.clearKittyPlacementsForCaptureReplay()
                        self.tdel.bufferActivated(source: self)
                        self.buffer.x = 0
                        self.buffer.y = 0
                        if !trimmed.isEmpty {
                            self.parseTmuxPaneContent(trimmed)
                        }
#if DEBUG
                        var altNonBlank = 0
                        for row in 0..<self.rows {
                            if self.buffer.lines[self.buffer.yBase + row].hasAnyContent() {
                                altNonBlank += 1
                            }
                        }
                        print("tmux: phase 1 alt post-render: \(altNonBlank)/\(self.rows) non-blank, cursor=(\(self.buffer.x),\(self.buffer.y)) yBase=\(self.buffer.yBase)")
#endif
                    } else {
                        // normal mode: clear visible rows preserving scrollback
                        // history, so stale content from phase 3 or previous
                        // session doesn't show below new content
                        if self.tmuxCaptureNeedsClear {
#if DEBUG
                            print("tmux: phase 1 full clear: yBase=\(self.buffer.yBase)")
#endif
                            self.buffer.clear()
                            self.buffer.fillViewportRows()
                        } else {
                            let blank = self.buffer.getBlankLine(
                                attribute: CharData.defaultAttr)
                            for row in 0..<self.rows {
                                self.buffer.lines[self.buffer.yBase + row] =
                                    BufferLine(from: blank)
                            }
                        }
                        self.tmuxCaptureNeedsClear = false
                        self.buffer.x = 0
                        self.buffer.y = 0
                        if !trimmed.isEmpty {
                            self.parseTmuxPaneContent(trimmed)
                        }
#if DEBUG
                        // log visible area after render
                        var postNonBlank = 0
                        for row in 0..<self.rows {
                            let line = self.buffer.lines[self.buffer.yBase + row]
                            if line.hasAnyContent() {
                                postNonBlank += 1
                            }
                        }
                        print("tmux: phase 1 post-render: \(postNonBlank)/\(self.rows) non-blank, cursor=(\(self.buffer.x),\(self.buffer.y))")
#endif
                    }

                default:
                    break
                }

                return true
            }
            return false
        }
    }

    /// `tmux capture-pane -e` emits SO/SI around cells that used DEC line
    /// drawing, but it does not replay the original `ESC ) 0` charset
    /// designation.  A fresh restore resets our charset state, so seed the
    /// capture replay with tmux's assumption: G0 is default text and G1 is
    /// DEC Special Graphics.
    func prepareForTmuxCapturePaneReplay()
    {
        let decSpecialKey = Character("0").asciiValue!
        let decSpecial: [UInt8: String]?
        objc_sync_enter(CharSets.allLocker)
        decSpecial = CharSets.all[decSpecialKey]
        objc_sync_exit(CharSets.allLocker)

        setgLevel(0)
        setgCharset(0, charset: CharSets.defaultCharset)
        setgCharset(1, charset: decSpecial)
    }
    
    func cmdSet8BitControls ()
    {
        cc.send8bit = true
    }

    func cmdSet7BitControls ()
    {
        cc.send8bit = false
    }

    func emitScroll (_ x: Int)
    {
        // In the original code, it is mediocre accessibility, so likely will remove this
    }
    
    func emitChar (_ ch: Character)
    {
        // In the original code, it is mediocre accessibility, so likely will remove this
    }

    public var anyImages = false

    // images are cheap to send and expensive to keep, as a few kilobytes of sixel
    // decode to a 16MB bitmap, and the buffer keeps them alive for as long as they
    // are in the scrollback; past this many bytes the oldest images are released
    static let maxImageBytes = 256 * 1024 * 1024
    var imageAtoms: [(code: UInt16, bytes: Int)] = []
    var imageBytes = 0

    func retainImage (_ image: ImageCell, _ token: TinyAtom) {
        let size = image.image.size
#if os(iOS)
        let scale = image.image.scale
#else
        let scale = CGFloat(1)
#endif
        let bytes = Int(4 * size.width * size.height * scale * scale)
        imageAtoms.append((token.code, bytes))
        imageBytes += bytes
        guard imageBytes > Terminal.maxImageBytes else {
            return
        }

        // forget images the payload collector already released
        imageAtoms.removeAll { atoms.resolve (TinyAtom (code: $0.code)) == nil }
        imageBytes = imageAtoms.reduce(0) { $0 + $1.bytes }
        while imageBytes > Terminal.maxImageBytes && imageAtoms.count > 1 {
            let oldest = imageAtoms.removeFirst()
            imageBytes -= oldest.bytes
            atoms.release (code: oldest.code)
        }
    }

    func image (_ image: ImageCell) {
        guard let token = atoms.lookup (value: image) else {
            return
        }
        retainImage (image, token)

        // insert image into buffer, the width comes from the remote and can be anything,
        // while a cell wider than the line breaks reflow
        let width = image.width ?? 1
        let size = Int8(min(max(width, 1), cols, 127))
        var charData = CharData(attribute: Attribute.empty, char: " ", size: size)
        charData.setPayload(atom: token)
        insertCharacter(charData)
        updateRange (buffer.y)
        
        if var height = image.height {
            // we should perhaps insert lines to match full height but this doesn't match iterm behaviour
            //while height > 1 {
                cmdLineFeed()
                updateRange (buffer.y)
            //    height -= 1
            //}
        }
        
        anyImages = true
    }
    
    //
    // Because data might not be complete, we need to put back data that we read to process on
    // a future read.  To prepare for reading, on every call to parse, the prepare method is
    // given the new ArraySlice to read from.
    //
    // the `hasNext` describes whether there is more data left on the buffer, and `bytesLeft`
    // returnes the number of bytes left.   The `getNext` method fetches either the next
    // value from the putback buffer, or when it is empty, it returns it from the buffer that
    // was passed during prepare.
    //
    // Additionally, the terminal parser needs to reset the parser state on demand, and
    // that is surfaced via reset
    //
    struct ReadingBuffer {
        var putbackBuffer: [UInt8] = []
        var rest:ArraySlice<UInt8> = [][...]
        var idx = 0
        var count:Int = 0
        
        // Invoke this method at the beginning of parse
        mutating func prepare (_ data: ArraySlice<UInt8>)
        {
            assert (rest.count == 0)
            rest = data
            count = putbackBuffer.count + data.count
            idx = 0
        }
        
        func hasNext () -> Bool {
            idx < count
        }
        
        func bytesLeft () -> Int
        {
            count-idx
        }
        
        mutating func getNext () -> UInt8
        {
            if idx < putbackBuffer.count {
                let v = putbackBuffer [idx]
                idx += 1
                return v
            }
            let v = rest [idx-putbackBuffer.count+rest.startIndex]
            idx += 1
            return v
        }
        
        // Puts back the code, and everything that was pending
        mutating func putback (_ code: UInt8)
        {
            var newPutback: [UInt8] = [code]
            let left = bytesLeft()
            for _ in 0..<left {
                newPutback.append (getNext ())
            }
            putbackBuffer = newPutback
            rest = [][...]
        }
        
        mutating func done  ()
        {
            if idx < putbackBuffer.count {
                putbackBuffer.removeFirst(idx)
            } else {
                putbackBuffer = []
            }
            rest = [][...]
        }
        
        mutating func reset ()
        {
            putbackBuffer = []
            idx = 0
        }
    }
    
    var readingBuffer = ReadingBuffer ()
    
    func printStateReset ()
    {
        readingBuffer.reset ()
    }
    
    // This variable holds the last location that we poked a Character on.   This is required
    // because combining unicode characters come after the character, so we need to poke back
    // at this location.   We track the buffer (so we can distinguish Alt/Normal), the buffer line
    // that we fetched, and the column.
    var lastBufferStorage: (buffer: Buffer, y: Int, x: Int, cols: Int, rows: Int)? = nil
    
    var lastBufferCol: Int = 0
    
    func handlePrint (_ data: ArraySlice<UInt8>)
    {
        let buffer = self.buffer
        readingBuffer.prepare(data)

#if xxx_DEBUG
        var nullTerminated = [UInt8](data)
        nullTerminated.append(0)
        print("handlePrint y+yDisp=\(buffer.y + buffer.yDisp): \(String(cString: nullTerminated))")
#endif
        let startY = buffer.y
        updateRange (buffer.y)
        while readingBuffer.hasNext() {
            var ch: Character = " "
            var chWidth: Int = 0
            let code = readingBuffer.getNext()
            
            let n = UnicodeUtil.expectedSizeFromFirstByte(code)

            if n == -1 || n == 1 {
                // n == -1 means an Invalid UTF-8 sequence, client sent us some junk, happens if we run
                // with the wrong locale set for example if LANG=en, still we handle it here

                // get charset replacement character
                // charset are only defined for ASCII, therefore we only
                // search for an replacement char if code < 127
                var chSet = false
                if code < 127 && charset != nil {
                    
                    // Notice that the charset mapping can contain the dutch unicode sequence for "ij",
                    // so it is not a simple byte, it is a Character
                    if let str = charset! [UInt8 (code)] {
                        ch = str.first!
                        
                        // Every single mapping in the charset only takes one slot
                        chWidth = 1
                        chSet = true
                    }
                }
                
                if chSet == false {
                    let rune = UnicodeScalar (code)
                    chWidth = UnicodeUtil.columnWidth(rune: rune)
                    ch = Character (rune)
                }
            } else if readingBuffer.bytesLeft() >= (n-1) {
                var x : [UInt8] = [code]
                for _ in 1..<n {
                    x.append (readingBuffer.getNext())
                }
                x.append(0)
                x.withUnsafeBytes { ptr in
                    let unsafeBound = ptr.bindMemory(to: UInt8.self)
                    let unsafePointer = unsafeBound.baseAddress!
                    
                    let s = String (cString: unsafePointer)
                    ch = s.first ?? Character (" ")

                    // Now the challenge is that we have a character, not a rune, and we want to compute
                    // the width of it.
                    if ch.unicodeScalars.count == 1 {
                        chWidth = UnicodeUtil.columnWidth(rune: ch.unicodeScalars.first!)
                    } else {
                        chWidth = 0
                        for scalar in ch.unicodeScalars {
                            chWidth = max (chWidth, UnicodeUtil.columnWidth(rune: scalar))
                        }
                    }
                }
            } else {
                readingBuffer.putback (code)
                return
            }

            if let firstScalar = ch.unicodeScalars.first {
                // If this is a Unicode combining character or a variation selector
                let isVariationSelector = (firstScalar.value >= 0xFE00 && firstScalar.value <= 0xFE0F) ||
                                          (firstScalar.value >= 0xE0100 && firstScalar.value <= 0xE01EF)
                if firstScalar.properties.canonicalCombiningClass != .notReordered || isVariationSelector {
                    // Determine if the last time we poked at a character is still valid
                    if let last = lastBufferStorage {
                        if last.buffer === buffers.active && last.cols == cols && last.rows == rows {
                            
                            // Fetch the old character, and attempt to combine it:
                            let existingLine = buffer.lines [last.y]
                            let lastx = last.x >= cols ? cols-1 : last.x
                            var cd = existingLine [lastx]
                            let existing = cd.getCharacter (graphemes)

                            // every combination rebuilds and interns the whole cluster, so an
                            // endless run of marks on one cell is quadratic in time and memory
                            if existing.unicodeScalars.count >= MAXIMUM_CELL_SCALARS {
                                continue
                            }

                            // Attemp the combination
                            let newStr = String ([existing, ch])
                            
                            // If the resulting string is 1 grapheme cluster, then it combined properly
                            if newStr.count == 1 {
                                if let newCh = newStr.first {
                                    cd.setValue(char: newCh, size: Int32 (cd.width), graphemes: graphemes)
                                    existingLine [lastx] = cd
                                    updateRange (last.y)
                                    continue
                                }
                            }
                        }
                    }
                }
            }
            // The accessibility stack might not need this
            //let screenReaderMode = options.screenReaderMode
            //if screenReaderMode {
            //    emitChar (ch)
            //}
            var charData = makeCharData (attribute: curAttr, char: ch, size: Int8 (chWidth))
            if let link = currentHyperlink {
                charData.setPayload (atom: link)
            }
            insertCharacter (charData)
        }
        updateRange (buffer.y)
        informLineChangeInterval(startY, buffer.y)
        readingBuffer.done ()
    }
    
    /// Builds a `CharData` for a character, interning multi-scalar graphemes in
    /// this terminal's `GraphemeTable`. Use this instead of `CharData(attribute:
    /// char:size:)` whenever the character can be a real grapheme cluster.
    func makeCharData (attribute: Attribute, char: Character, size: Int8 = 1) -> CharData
    {
        if char.utf16.count == 1 {
            return CharData (rawCode: Int32 (char.utf16.first!), attribute: attribute, size: size)
        }
        return CharData (rawCode: graphemes.intern (char), attribute: attribute, size: size)
    }

    // Inserts the specified character with the computed width into the next cell, following
    // the rules for wrapping around, scrolling and overflow expected in the terminal.
    func insertCharacter (_ charData: CharData)
    {
        feedStats.glyphs += 1
        var chWidth = Int (charData.width)
#if xxx_DEBUG
        print("insertCharacter y = \(buffer.y): \(charData.getCharacter(graphemes))")
        if chWidth > 1 || charData.getCharacter(graphemes) == "x" {
            print("\(charData).width = \(chWidth)")
        }
#endif
        var bufferRow = buffer.lines [buffer.y + buffer.yBase]

        let right = marginMode ? buffer.marginRight : cols - 1
        // goto next line if ch would overflow
        // TODO: needs a global min terminal width of 2
        // FIXME: additionally ensure chWidth fits into a line
        //   -->  maybe forbid cols<xy at higher level as it would
        //        introduce a bad runtime penalty here
        if buffer.x + chWidth - 1 > right {
            // autowrap - DECAWM
            // automatically wraps to the beginning of the next line
            if wraparound {
                buffer.x = marginMode ? buffer.marginLeft : 0

                if buffer.y >= buffer.scrollBottom {
                    scroll (isWrapped: true)
                } else {
                    // The line already exists (eg. the initial viewport), mark it as a
                    // wrapped line
#if xxx_DEBUG
                    print("wrapped from line \(buffer.y + buffer.yBase): \(buffer.lines[buffer.y + buffer.yBase].translateToString(graphemes: graphemes))")
#endif
                    buffer.y += 1
                    buffer.lines [buffer.y + buffer.yBase].isWrapped = true
                }
                // row changed, get it again
                bufferRow = buffer.lines [buffer.y + buffer.yBase]
            } else {
                if (chWidth == 2) {
                    // FIXME: check for xterm behavior
                    // What to do here? We got a wide char that does not fit into last cell
                    return
                }
                // FIXME: Do we have to set buffer.x to cols - 1, if not wrapping?
                buffer.x = right
            }
        }

        var empty = CharData.Null
        empty.attribute = curAttr
        // insert mode: move characters to right
        if insertMode {
            // right shift cells according to the width
            bufferRow.insertCells (pos: buffer.x, n: chWidth, rightMargin: marginMode ? buffer.marginRight : cols-1, fillData: empty)
            // test last cell - since the last cell has only room for
            // a halfwidth char any fullwidth shifted there is lost
            // and will be set to eraseChar
            let lastCell = bufferRow [cols - 1]
            if lastCell.width == 2 {
                bufferRow [cols - 1] = empty
            }
        }

        // write current char to buffer and advance cursor
        lastBufferStorage = (buffer, buffer.y + buffer.yBase, buffer.x, cols, rows)
        if buffer.x >= cols {
            buffer.x = cols-1
        }
        bufferRow [buffer.x] = charData
        buffer.x += 1

        // fullwidth char - also set next cell to placeholder stub and advance cursor
        // for graphemes bigger than fullwidth we can simply loop to zero
        // we already made sure above, that buffer.x + chWidth will not overflow right
        if chWidth > 0 {
            chWidth -= 1
            while chWidth != 0 && buffer.x < buffer.cols {
                bufferRow [buffer.x] = empty
                buffer.x += 1
                chWidth -= 1
            }
        }
    }

    func cmdLineFeed ()
    {
        cmdLineFeedBasic ()
    }
    
    func cmdLineFeedBasic ()
    {
        let buffer = self.buffer
        let by = buffer.y

        // margins left over after DECLRMM was reset must not stop the scroll (upstream e4b7272)
        let canScroll = !marginMode || (buffer.x >= buffer.marginLeft && buffer.x <= buffer.marginRight)

        if by == buffer.scrollBottom {
            if canScroll {
                scroll(isWrapped: false)
            }
        } else if by == rows - 1 {
        } else {
                buffer.y = by + 1
        }

        // If the end of the line is hit, prevent this action from wrapping around to the next line.
        if buffer.x >= cols {
            buffer.x -= 1
        }

        // This event is emitted whenever the terminal outputs a LF or NL.
        emitLineFeed()
        if lineFeedMode {
            buffer.x = usingMargins() ? buffer.marginLeft : 0
        }
    }
    
    //
    // Backspace handler (Control-h)
    //
    func cmdBackspace () {
#if xxx_DEBUG
        print("cmdBackspace")
#endif
        let buffer = self.buffer
        restrictCursor(!reverseWraparound)
        
        let left = marginMode ? buffer.marginLeft : 0
        let right = marginMode ? buffer.marginRight : buffer.cols-1

        if buffer.x > left {
            buffer.x -= 1
        } else if reverseWraparound {
            if buffer.x <= left {
                if buffer.y > buffer.scrollTop && buffer.y <= buffer.scrollBottom && (buffer.lines [buffer.y + buffer.yBase].isWrapped || marginMode) {
                    if !marginMode {
                        buffer.lines [buffer.y + buffer.yBase].isWrapped = false
                    }
                    
                    buffer.y -= 1
                    buffer.x = right
                // TODO: find actual last cell based on width used
                } else if buffer.y == buffer.scrollTop {
                    buffer.x = right
                    buffer.y = buffer.scrollBottom
                } else if buffer.y > 0 {
                    buffer.x = right
                    buffer.y -= 1
                }
            }
        } else {
            if buffer.x < left && buffer.x > 0 {
                // This compensates for the scenario where backspace is supposed to move one step
                // backwards if the "x" position is behind the left margin.
                // Test BS_MovesLeftWhenLeftOfLeftMargin
                buffer.x -= 1
            } else if buffer.x > left {
                // If we have not reached the limit, we can go back, otherwise stop at the margin
                // Test BS_StopsAtLeftMargin
                buffer.x -= 1
            
            }
        }
    }
    
    func cmdCarriageReturn ()
    {
        let buffer = self.buffer
        if marginMode {
            if buffer.x < buffer.marginLeft {
                buffer.x = 0
            } else {
                buffer.x = buffer.marginLeft
            }
        } else {
            buffer.x = 0
        }
    }
    
    //
    // Horizontal tab (control-i)
    //
    func cmdTab ()
    {
        buffer.x = buffer.nextTabStop ()
    }

    // SO
    // ShiftOut (Control-N) Switch to alternate character set.  This invokes the G1 character set
    func cmdShiftOut ()
    {
        setgLevel (1)
    }
    
    // SI
    // ShiftIn (Control-O) Switch to standard character set.  This invokes the G0 character set
    func cmdShiftIn ()
    {
        setgLevel(0)
    }
    
    // Operating System Commands (OSC)
    
    func resetAllColors ()
    {
        ansiColors = defaultAnsiColors
        tdel.colorChanged (source: self, idx: nil)
    }
    
    func resetColor (_ number: Int)
    {
        if number > 255 {
            return
        }
        ansiColors [number] = defaultAnsiColors [number]
        tdel.colorChanged(source: self, idx: number)
    }
    
    func oscResetColor (_ data: ArraySlice<UInt8>)
    {
        if data == [] {
            resetAllColors()
        } else {
            if let param = String (bytes: data, encoding: .ascii) {
                let colors = param.split(separator: ";")
                for color in colors {
                    resetColor (Int (color) ?? 0)
                }
            }
        }
    }
    
    // Implements OSC 7 ; URL which records the current working directory
    func oscSetCurrentDirectory (_ data: ArraySlice<UInt8>)
    {
        if !tdel.isProcessTrusted(source: self) {
            return
        }
        var s = String (bytes:data, encoding: .utf8)
        if s == nil {
            s = String (bytes:data, encoding: .ascii)
        }
        if let txt = s {
            hostCurrentDirectory = txt
            tdel.hostCurrentDirectoryUpdated (source: self)
        }
    }
    
    // Implements OSC 6 ; URL which records the current document
    func oscSetCurrentDocument (_ data: ArraySlice<UInt8>)
    {
        if !tdel.isProcessTrusted(source: self) {
            return
        }
        var s = String (bytes:data, encoding: .utf8)
        if s == nil {
            s = String (bytes:data, encoding: .ascii)
        }
        if let txt = s {
            hostCurrentDocument = txt
            tdel.hostCurrentDocumentUpdated (source: self)
        }
    }

    /// OSC 8 hyperlink in effect for characters printed from now on, nil while
    /// no link is open. The link is part of the attribute state the way SGR is:
    /// every cell printed while it is set carries it and nothing else does. The
    /// previous implementation remembered the cursor position at the open and
    /// stamped every cell from there to the cursor at the close, which linked
    /// cells the application never wrote inside the link (rows crossed by
    /// cursor movement, the cell after the last character, and with scrollback
    /// present the rest of the last row) and left those stale on later
    /// diff-based repaints.
    var currentHyperlink: TinyAtom? = nil

    /// OSC 8 ; params ; URI ST opens a link, an empty URI closes it. The atom
    /// payload keeps the raw `params;URI` text so consumers can read the id.
    func oscHyperlink (_ data: ArraySlice<UInt8>)
    {
        let uri: ArraySlice<UInt8>
        if let separator = data.firstIndex (of: UInt8 (ascii: ";")) {
            uri = data [data.index (after: separator)...]
        } else {
            uri = data
        }
        if uri.isEmpty {
            currentHyperlink = nil
            return
        }
        let payload = String (bytes: data, encoding: .utf8) ?? ""
        currentHyperlink = atoms.lookup (value: payload)
    }
    
    // Copy to clipboard with sequence on the form:
    //    ESC ] 52 ; Pc ; Pd \a
    // Pc is the target: any combination of c,p,q,s,0-7.
    // We copy to clipboard when Pc is empty or contains "c".
    func oscClipboard(_ data: ArraySlice<UInt8>) {
        // find the semicolon separating target from base64 content
        guard let separatorIndex = data.firstIndex(of: UInt8(ascii: ";")) else {
            return
        }

        // only act on empty target (default) or when "c" (clipboard) is specified
        let target = data[data.startIndex..<separatorIndex]
        guard target.isEmpty || target.contains(UInt8(ascii: "c")) else {
            return
        }

        let base64 = Data(data[(data.index(after: separatorIndex))...])
        guard let content = Data(base64Encoded: base64) else {
            return
        }

        tdel.clipboardCopy(source: self, content)
    }
    
    // Notifications:
    //    ESC ] 777 ; notify ; [title] ; [body] \a
    func oscNotification(_ data: ArraySlice<UInt8>) {
        guard let text = String(bytes: data, encoding: .utf8) else {
            return
        }
        
        let parts = text.components(separatedBy: ";")
        guard parts.count >= 3,
              parts[0] == "notify" else {
            return
        }
        
        let title = parts[1]
        let body = parts[2...].joined(separator: ";")
        tdel.notify(source: self, title, body)
    }

    // parts of OSC 99 notifications sent with d=0, keyed by their i= identifier
    struct PendingDesktopNotification {
        var title = ""
        var body = ""
        var urgency: Int?
    }
    var pendingDesktopNotifications: [String: PendingDesktopNotification] = [:]

    // Desktop notifications, the kitty protocol:
    //    ESC ] 99 ; key=value:key=value ; payload ST
    // p= says whether the payload is the title (the default) or the body, e=1
    // that it is base64, and d=0 holds it until a later part with the same i=
    // arrives with d=1 (the default). Unknown keys and payload types are ignored.
    // See https://sw.kovidgoyal.net/kitty/desktop-notifications/
    func oscDesktopNotification(_ data: ArraySlice<UInt8>) {
        guard let separator = data.firstIndex(of: UInt8(ascii: ";")) else {
            return
        }
        var metadata: [Substring: Substring] = [:]
        let metadataText = String(decoding: data[data.startIndex..<separator], as: UTF8.self)
        for pair in metadataText.split(separator: ":") {
            let parts = pair.split(separator: "=", maxSplits: 1)
            if parts.count == 2 {
                metadata[parts[0]] = parts[1]
            }
        }
        let identifier = metadata["i"].map { Terminal.sanitizedNotificationIdentifier($0) }
        let payloadType = metadata["p"] ?? "title"

        if payloadType == "?" {
            // advertise what we act on, applications like OpenCode only send
            // notifications once they have seen title in the p= list
            sendResponse (cc.OSC, "99;i=\(identifier ?? "0"):p=?;a=focus:o=always,unfocused:p=title,body,?:u=0,1,2", cc.ST)
            return
        }
        guard payloadType == "title" || payloadType == "body" else {
            return
        }

        var payload = Data(data[data.index(after: separator)...])
        if metadata["e"] == "1" {
            guard let decoded = Data(base64Encoded: payload, options: .ignoreUnknownCharacters) else {
                return
            }
            payload = decoded
        }
        let text = Terminal.sanitizedNotificationText(String(decoding: payload, as: UTF8.self))

        let key = identifier ?? ""
        var pending = pendingDesktopNotifications.removeValue(forKey: key) ?? PendingDesktopNotification()
        if payloadType == "title" {
            pending.title += text
        } else {
            pending.body += text
        }
        if let urgency = metadata["u"].flatMap({ Int($0) }), (0...2).contains(urgency) {
            pending.urgency = urgency
        }

        if metadata["d"] == "0" {
            // bounded, so a program that never finishes a notification cannot grow this
            if pending.title.utf8.count + pending.body.utf8.count <= 16 * 1024,
               pendingDesktopNotifications.count < 16 {
                pendingDesktopNotifications[key] = pending
            }
            return
        }

        // a notification without a title uses its body as the title, and one
        // with neither is ignored
        var title = pending.title
        var body = pending.body
        if title.isEmpty {
            title = body
            body = ""
        }
        guard !title.isEmpty else {
            return
        }
        tdel.desktopNotification(source: self, DesktopNotification(identifier: identifier, title: title,
                                                                   body: body, urgency: pending.urgency))
    }

    // identifiers are echoed back to the application, so keep only the characters
    // the protocol allows to rule out injecting input through them
    static func sanitizedNotificationIdentifier(_ identifier: Substring) -> String {
        let allowed = Set("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-+.")
        return String(identifier.filter { allowed.contains($0) }.prefix(64))
    }

    // C0 and C1 control characters are not allowed in notification text
    static func sanitizedNotificationText(_ text: String) -> String {
        let scalars = text.unicodeScalars.map { scalar -> Unicode.Scalar in
            switch scalar.value {
            case 0..<0x20, 0x7f, 0x80...0x9f:
                return " "
            default:
                return scalar
            }
        }
        return String(String.UnicodeScalarView(scalars))
    }

    // OSC 9 carries ConEmu's commands, of which Windows Terminal takes 9;4 progress
    // and 9;9 current directory
    func oscConEmu(_ data: ArraySlice<UInt8>) {
        if data.starts(with: Array("9;".utf8)) {
            oscConEmuCurrentDirectory(data.dropFirst(2))
        } else {
            oscProgressReport(data)
        }
    }

    // OSC 9;9 current directory, as Windows Terminal documents it for the prompts of
    // cmd and PowerShell, a Windows path that may be quoted:
    //    ESC ] 9 ; 9 ; "C:\Users\x" ESC \
    // It sets hostCurrentDirectory to the URL OSC 7 would carry, file:///C:/Users/x
    func oscConEmuCurrentDirectory(_ data: ArraySlice<UInt8>) {
        if !tdel.isProcessTrusted(source: self) {
            return
        }
        guard var path = String(bytes: data, encoding: .utf8) else {
            return
        }
        if path.count >= 2, path.hasPrefix("\""), path.hasSuffix("\"") {
            path = String(path.dropFirst().dropLast())
        }
        guard let url = Terminal.directoryURL(conEmuPath: path) else {
            return
        }
        hostCurrentDirectory = url
        tdel.hostCurrentDirectoryUpdated(source: self)
    }

    // the file URL for a drive path, C:\x as file:///C:/x, or for a path that has the
    // form of a URL's path already, as from WSL. nil for others, such as \\server\share
    static func directoryURL(conEmuPath path: String) -> String? {
        let urlPath: String
        if path.range(of: "^[A-Za-z]:([/\\\\]|$)", options: .regularExpression) != nil {
            urlPath = "/" + path.replacingOccurrences(of: "\\", with: "/")
        } else if path.hasPrefix("/") && !path.hasPrefix("//") {
            urlPath = path
        } else {
            return nil
        }
        var components = URLComponents()
        components.scheme = "file"
        components.host = ""
        components.path = urlPath
        return components.string
    }

    // OSC 9;4 progress reporting:
    //    ESC ] 9 ; 4 ; <state> [; <progress>] \a
    // State: 0 = hide, 1 = normal, 2 = error, 3 = indeterminate, 4 = warning
    // Progress: 0-100 percentage. Windows Terminal and ConEmu accept the
    // progress being left out or empty, as in 9;4;0 or 9;4;3;, and take it as 0
    func oscProgressReport(_ data: ArraySlice<UInt8>) {
        guard let text = String(bytes: data, encoding: .utf8) else {
            return
        }

        let parts = text.split(separator: ";", maxSplits: 2, omittingEmptySubsequences: false)
        guard parts.count >= 2,
              parts[0] == "4",  // sub-command must be 4 for progress
              let stateValue = Int(parts[1]),
              let state = ProgressState(rawValue: stateValue) else {
            return
        }
        var progress = 0
        if parts.count == 3, !parts[2].isEmpty {
            guard let value = Int(parts[2]) else { return }
            progress = min(max(value, 0), 100)
        }

        tdel.progressUpdate(source: self, state: state, progress: progress)
    }
    
    // OSC 1337 is used by iTerm2 for imgcat and other things:
    //  https://iterm2.com/documentation-images.html
    func osciTerm2 (_ data: ArraySlice<UInt8>) {
        guard let content = String(bytes: data, encoding: .utf8) else {
            return
        }
        
        tdel.iTermContent(source: self, content)
    }
    
    // OSC 4
    func oscChangeOrQueryColorIndex (_ data: ArraySlice<UInt8>)
    {
        var parsePos = data.startIndex
        while parsePos <= data.endIndex {
            guard let p = data [parsePos...].firstIndex(of: UInt8 (ascii: ";")) else {
                return
            }
            let color = EscapeSequenceParser.parseInt(data [parsePos..<p])
            guard color < 256 else {
                return
            }
        
            // If the request is a query, reply with the current color definition
            if p+1 < data.endIndex && data [p+1] == UInt8 (ascii: "?") {
                sendOscColorResponse ("4;\(color)", tdel.getPaletteColor (source: self, index: color))
                parsePos = p+2
                if parsePos < data.endIndex && data [parsePos] == UInt8(ascii: ";"){
                    parsePos += 1
                }
                continue
            }
    
            //let str = String (bytes:data, encoding: .ascii) ?? ""
            //print ("Parsing color definition \(str)")

            parsePos = p + 1
        
            let end = data [parsePos...].firstIndex(of: UInt8(ascii: ";")) ?? data.endIndex
            
            if let newColor = TermColor.parseColor (data [parsePos..<end]) {
                ansiColors [color] = newColor
                tdel.colorChanged (source: self, idx: color)
            }
            parsePos = end+1
        }
        
        //log ("Attempt to set the text Foreground color \(str)")
    }
    
    /// OSC 4, 10, 11 and 12 all accept "?" in place of a color specification to
    /// query the color currently in effect
    func isOscColorQuery (_ data: ArraySlice<UInt8>) -> Bool
    {
        return data.first == UInt8 (ascii: "?")
    }

    /// Answers an OSC color query, e.g. `ESC ] 11 ; rgb:1c1c/1c1c/1c1c ST`, using
    /// the same terminator the query arrived with the way xterm does, since
    /// applications that ask with BEL tend to scan for BEL in the reply.
    func sendOscColorResponse (_ code: String, _ color: TermColor)
    {
        let terminator = parser.oscTerminatedWithBel ? [ControlCodes.BEL] : cc.ST
        sendResponse (cc.OSC, "\(code);\(color.formatAsXcolor())", terminator)
    }

    func oscSetTextForeground (_ data: ArraySlice<UInt8>)
    {
        if isOscColorQuery (data) {
            sendOscColorResponse ("10", tdel.getColors (source: self).foreground)
            return
        }
        if let foreground = TermColor.parseColor(data) {
            foregroundColor = foreground
            tdel.setForegroundColor(source: self, color: foreground)
        }
    }

    func oscSetTextBackground (_ data: ArraySlice<UInt8>)
    {
        if isOscColorQuery (data) {
            sendOscColorResponse ("11", tdel.getColors (source: self).background)
            return
        }
        if let background = TermColor.parseColor(data) {
            backgroundColor = background
            tdel.setBackgroundColor(source: self, color: background)
        }
    }

    /// OSC 12 sets the cursor color, which we do not track, but the query is
    /// answered so applications probing the cursor are not left waiting
    func oscSetCursorColor (_ data: ArraySlice<UInt8>)
    {
        guard isOscColorQuery (data) else {
            return
        }
        let cursor = tdel.getCursorColor (source: self) ?? tdel.getColors (source: self).foreground
        sendOscColorResponse ("12", cursor)
    }

    //
    // ESC E
    // C1.NEL
    //   DEC mnemonic: NEL (https://vt100.net/docs/vt510-rm/NEL)
    //   Moves cursor to first position on next line.
    //
    func cmdNextLine ()
    {
        buffer.x = usingMargins () ? buffer.marginLeft : 0
        cmdIndex ()
    }

    /**
     * ESC H
     * C1.HTS
     *   DEC mnemonic: HTS (https://vt100.net/docs/vt510-rm/HTS.html)
     *   Sets a horizontal tab stop at the column position indicated by
     *   the value of the active column when the terminal receives an HTS.
     *
     * @vt: #Y   C1    HTS   "Horizontal Tabulation Set" "\x88"    "Places a tab stop at the current cursor position."
     * @vt: #Y   ESC   HTS   "Horizontal Tabulation Set" "ESC H"   "Places a tab stop at the current cursor position."
     */
    func cmdTabSet ()
    {
        buffer.tabSet (pos: buffer.x)
    }
    
    //
    // CSI Ps @
    // Insert Ps (Blank) Character(s) (default = 1) (ICH).
    //
    func cmdInsertChars (_ pars: [Int], _ collect: cstring)
    {
        // Do nothing if we are outside the margin
        if marginMode && (buffer.x < buffer.marginLeft || buffer.x > buffer.marginRight) {
            return
        }
        let cd = CharData (attribute: eraseAttr ())
        let buffer = self.buffer
        
        buffer.lines [buffer.y + buffer.yBase].insertCells (pos: buffer.x, n: pars.count > 0 ? max (pars [0], 1) : 1, rightMargin: marginMode ? buffer.marginRight : cols-1, fillData: cd)

        updateRange (buffer.y)
    }
    
    //
    // CSI Ps A
    // Cursor Up Ps Times (default = 1) (CUU).
    //
    func cmdCursorUp (_ pars: [Int], _ collect: cstring)
    {
        let param = max (pars.count > 0 ? pars [0] : 1, 1)
        let buffer = self.buffer
        var top = buffer.scrollTop
        
        if buffer.y < top {
            top = 0
        }
        if (buffer.y - param < top) {
            buffer.y = top
        } else {
            buffer.y -= param
        }
    }
    
    //
    // CSI Ps B
    // Cursor Down Ps Times (default = 1) (CUD).
    //
    func cmdCursorDown (_ pars: [Int], _ collect: cstring)
    {
        let buffer = self.buffer
        let param = max (pars.count > 0 ? pars [0] : 1, 1)
        
        var bottom = buffer.scrollBottom
        // When the cursor starts below the scroll region, CUD moves it down to the
        // bottom of the screen.
        if buffer.y > bottom {
            bottom = buffer.rows-1
        }
        let newY = buffer.y + param

        if newY >= bottom {
                buffer.y = bottom
        } else {
                buffer.y = newY
        }
        // If the end of the line is hit, prevent this action from wrapping around to the next line.
        if buffer.x >= cols {
                buffer.x -= 1
        }
    }
    
    //
    // CSI Ps B
    // Cursor Forward Ps Times (default = 1) (CUF).
    //
    func cmdCursorForward (_ pars: [Int], _ collect: cstring)
    {
        cursorForward(count: pars.count > 0 ? pars [0] : 1)
    }
    
    func cursorForward (count: Int)
    {
        var right = marginMode ? buffer.marginRight : cols-1

        // When the cursor starts after the right margin, CUF moves to the full width
        if buffer.x > right {
            right = buffer.cols - 1
        }
        buffer.x += (max (count, 1))
        if buffer.x > right {
            buffer.x = right
        }
    }

    //
    // CSI Ps D
    // Cursor Backward Ps Times (default = 1) (CUB).
    //
    func cmdCursorBackward (_ pars: [Int], _ collect: cstring)
    {
        cursorBackward(count: pars.count > 0 ? pars [0] : 1)
    }
    
    func cursorBackward (count: Int)
    {
        let buffer = self.buffer

        // What is our left margin - depending on the settings.
        var left = marginMode ? buffer.marginLeft : 0

        // If the cursor is positioned before the margin, we can go backwards to the first column
        if buffer.x < left {
            left = 0
        }
        let newX = buffer.x - max (1, count)
        if newX < left {
                buffer.x = left
        } else {
            buffer.x = newX
        }
    }

    //
    // CSI Ps I
    //   Cursor Forward Tabulation Ps tab stops (default = 1) (CHT).
    //
    func cmdCursorForwardTab (_ pars: [Int], _ collect: cstring)
    {
        let param = min (cols-1, max (pars.count > 0 ? pars [0] : 1, 1))
        for _ in 0..<param {
            buffer.x = buffer.nextTabStop ()
        }
    }
    
    /**
     * Restrict cursor to viewport size / scroll margin (origin mode)
     * - Parameter limitCols: by default it is true, but the reverseWraparound mechanism in Backspace needs `x` to go beyond.
     */
    func restrictCursor(_ limitCols: Bool = true)
    {
        buffer.x = min (cols - (limitCols ? 1 : 0), max (0, buffer.x))
        buffer.y = originMode
            ? min (buffer.scrollBottom, max (buffer.scrollTop, buffer.y))
            : min (rows - 1, max (0, buffer.y))
        
        updateRange(buffer.y)
    }

    //
    // CSI Ps ; Ps H
    // Cursor Position [row;column] (default = [1,1]) (CUP).
    //
    func cmdCursorPosition (_ pars: [Int], _ collect: cstring)
    {
        setCursor (col: pars.count >= 2 ? (max (1, pars [1])-1) : 0, row: pars [0] - 1)
    }
    
    func setCursor (col: Int, row: Int)
    {
        updateRange(buffer.y)
        if originMode {
            buffer.x = col + (usingMargins () ? buffer.marginLeft : 0)
            buffer.y = buffer.scrollTop + row
        } else {
            buffer.x = col
            buffer.y = row
        }
        restrictCursor ()
    }

    //
    // CSI Ps E
    // Cursor Next Line Ps Times (default = 1) (CNL).
    // same as CSI Ps B?
    //
    func cmdCursorNextLine (_ pars: [Int], _ collect: cstring)
    {
        cmdCursorDown(pars, collect)
        buffer.x = buffer.marginLeft

        //return
        //let buffer = self.buffer
        //let param = max (pars.count > 0 ? pars [0] : 1, 1)
        //
        //var bottom = buffer.scrollBottom
        //// When the cursor starts below the scroll region, CUD moves it down to the
        //// bottom of the screen.
        //if buffer.y > bottom {
        //    bottom = buffer.rows-1
        //}
        //let newY = buffer.y + param
        //
        //if newY >= bottom {
        //        buffer.y = bottom
        //} else {
        //        buffer.y = newY
        //}
        //// If the end of the line is hit, prevent this action from wrapping around to the next line.
        //if buffer.x >= cols {
        //        buffer.x -= 1
        //}
        //buffer.x = buffer.marginLeft
    }

    //
    // CSI Ps F
    // Cursor Preceding Line Ps Times (default = 1) (CPL).
    // reuse CSI Ps A ?
    //
    func cmdCursorPrecedingLine (_ pars: [Int], _ collect: cstring)
    {
        cmdCursorUp(pars, collect)
        buffer.x = buffer.marginLeft
        
        //let param = max (pars.count > 0 ? pars [0] : 1, 1)
        //let buffer = self.buffer
        //var top = buffer.scrollTop
        //
        //if buffer.y < top {
        //    top = 0
        //}
        //if (buffer.y - param < top) {
        //    buffer.y = top
        //} else {
        //    buffer.y -= param
        //}
        //buffer.x = buffer.marginLeft
    }

    //
    // CSI Ps G
    // Cursor Character Absolute  [column] (default = [row,1]) (CHA).
    //
    func cmdCursorCharAbsolute (_ pars: [Int], _ collect: cstring)
    {
        let buffer = self.buffer
        let param = max (pars.count > 0 ? pars [0] : 1, 1)

        if usingMargins() {
            // with origin mode the column counts from the left margin and stops at the right one
            buffer.x = min (buffer.marginLeft + min (param - 1, cols - 1), buffer.marginRight)
        } else {
            buffer.x = min (param - 1, cols - 1)
        }
    }

    //
    // CSI Ps K  Erase in Line (EL).
    //     Ps = 0  -> Erase to Right (default).
    //     Ps = 1  -> Erase to Left.
    //     Ps = 2  -> Erase All.
    // CSI ? Ps K
    //   Erase in Line (DECSEL).
    //     Ps = 0  -> Selective Erase to Right (default).
    //     Ps = 1  -> Selective Erase to Left.
    //     Ps = 2  -> Selective Erase All.
    //
    func cmdEraseInLine (_ pars: [Int], _ collect: cstring)
    {
        feedStats.lineErases += 1
        let p = pars.count == 0 ? 0 : pars [0]

        switch p {
        case 0:
            eraseInBufferLine (y: buffer.y, start: buffer.x, end: cols)
        case 1:
            eraseInBufferLine (y: buffer.y, start: 0, end: buffer.x + 1)
        case 2:
            eraseInBufferLine (y: buffer.y, start: 0, end: cols)
        default:
            break
        }
        updateRange (buffer.y)
    }

    //
    // CSI Ps J  Erase in Display (ED).
    //     Ps = 0  -> Erase Below (default).
    //     Ps = 1  -> Erase Above.
    //     Ps = 2  -> Erase All.
    //     Ps = 3  -> Erase Saved Lines (xterm).
    // CSI ? Ps J
    //   Erase in Display (DECSED).
    //     Ps = 0  -> Selective Erase Below (default).
    //     Ps = 1  -> Selective Erase Above.
    //     Ps = 2  -> Selective Erase All.
    //
    func cmdEraseInDisplay (_ pars: [Int], _ collect: cstring)
    {
        feedStats.lineErases += 1
        let p = pars.count == 0 ? 0 : pars [0]
        if p == 2 || p == 3 {
            // wiping the whole display (or scrollback) is how shells clear and
            // how full-screen apps hand the screen over; either way the
            // erase-then-redraw habit of the previous application is over
            feedStats.appTransition = true
        }
        var j: Int
        switch p {
        case 0:
            j = buffer.y
            updateRange (j)
            eraseInBufferLine (y: j, start: buffer.x, end: cols, clearWrap: buffer.x == 0)
            j += 1
            while j < rows {
                resetBufferLine (y: j)
                j += 1
            }
            updateRange (j - 1)
            
        case 1:
            j = buffer.y
            updateRange (j)
            // Deleted front part of line and everything before. This line will no longer be wrapped.
            eraseInBufferLine (y: j, start: 0, end: buffer.x + 1, clearWrap: true)
            if buffer.x + 1 >= cols {
                // Deleted entire previous line. This next line can no longer be wrapped.
                buffer.lines [j + 1].isWrapped = false
            }
            while (j != 0) {
                j -= 1
                resetBufferLine (y: j)
            }
            updateRange (0)
        case 2:
            j = rows
            updateRange (j - 1)
            while (j != 0) {
                j -= 1
                resetBufferLine (y: j)
            }
            if hasKittyPlacements {
                // kitty clears the images on the screen, like a=d,d=a; virtual placements
                // and image data stay, as a client that prints Unicode placeholders
                // transmits once and prints them again after clearing (Claude Code
                // redraws with ESC[2J ESC[3J ESC[H)
                clearKittyPlacementsForEraseDisplay ()
            }
            updateRange (0)
        case 3:
            // Clear scrollback (everything not in viewport)
            let scrollBackSize = buffer.lines.count - rows
            if scrollBackSize > 0 {
                buffer.lines.trimStart (count: scrollBackSize)
                buffer.linesTop = 0
                buffer.yBase = max (buffer.yBase - scrollBackSize, 0)
                buffer.yDisp = max (buffer.yDisp - scrollBackSize, 0)
                if hasKittyPlacements {
                    // placements in the removed lines go with them
                    shiftKittyPlacementRows (by: -scrollBackSize)
                }
            }
            informLineChangeInterval(0, rows - 1)
            break;
        default:
            break
        }
    }

    //
    // Helper method to erase cells in a terminal row.
    // The cell gets replaced with the eraseChar of the terminal.
    // - Parameter y: row index
    // - Parameter start: first cell index to be erased
    // - Parameter end:   end - 1 is last erased cell
    //
    func eraseInBufferLine (y: Int, start: Int, end: Int, clearWrap: Bool = false)
    {
        let line = buffer.lines [buffer.yBase + y]
        let cd = CharData (attribute: eraseAttr ())
        line.replaceCells (start: start, end: end, fillData: cd)
        if clearWrap {
            line.isWrapped = false
        }
    }
    
    //
    // CSI Ps L
    // Insert Ps Line(s) (default = 1) (IL).
    //
    func cmdInsertLines (_ pars: [Int], _ collect: cstring)
    {
        let buffer = self.buffer
        if buffer.y < buffer.scrollTop || buffer.y > buffer.scrollBottom {
            return
        }
        // no point inserting more lines than the available rows, as in cmdDeleteLines
        var p = min (buffer.rows+1, max (pars.count == 0 ? 1 : pars [0], 1))
        let row = buffer.y + buffer.yBase

        let scrollBottomRowsOffset = rows - 1 - buffer.scrollBottom
        let scrollBottomAbsolute = rows - 1 + buffer.yBase - scrollBottomRowsOffset + 1
        
        let ea = eraseAttr ()
        if marginMode {
            if buffer.x >= buffer.marginLeft && buffer.x <= buffer.marginRight {
                let columnCount = buffer.marginRight-buffer.marginLeft+1
                let rowCount = buffer.scrollBottom-buffer.scrollTop
                for _ in 0..<p {
                    for i in (0..<rowCount).reversed() {
                        let src = buffer.lines [row+i]
                        let dst = buffer.lines [row+i+1]
                        
                        dst.copyFrom(src, srcCol: buffer.marginLeft, dstCol: buffer.marginLeft, len: columnCount)
                    }
                    
                    let last = buffer.lines [row]
                    last.fill (with: CharData (attribute: ea), atCol: buffer.marginLeft, len: columnCount)
                }
            }
        } else {
            for _ in 0..<p {
                p -= 1
                // test: echo -e '\e[44m\e[1L\e[0m'
                // blankLine(true) - xterm/linux behavior
                buffer.lines.splice (start: scrollBottomAbsolute - 1, deleteCount: 1, items: [],
                                     change: updateLine)
                let newLine = buffer.getBlankLine (attribute: ea)
                buffer.lines.splice (start: row, deleteCount: 0, items: [newLine], change: updateLine)
            }
        }
        // this.maxRange();
        updateRange (buffer.y)
        updateRange (buffer.scrollBottom)
        informLineChangeInterval(buffer.y, buffer.scrollBottom)
    }
    
    //
    // ESC ( C
    //   Designate G0 Character Set, VT100, ISO 2022.
    // ESC ) C
    //   Designate G1 Character Set (ISO 2022, VT100).
    // ESC * C
    //   Designate G2 Character Set (ISO 2022, VT220).
    // ESC + C
    //   Designate G3 Character Set (ISO 2022, VT220).
    // ESC - C
    //   Designate G1 Character Set (VT300).
    // ESC . C
    //   Designate G2 Character Set (VT300).
    // ESC / C
    //   Designate G3 Character Set (VT300). C = A  -> ISO Latin-1 Supplemental. - Supported?
    //
    func selectCharset (_ p: ArraySlice<UInt8>)
    {
        if p.count == 2 {
            // print ("Settin charset to \(p[1])")
        }
        
        if (p.count != 2) {
            cmdSelectDefaultCharset ()
            return
        }
        var ch: UInt8
        var charset: [UInt8:String]?
        
        objc_sync_enter(CharSets.allLocker)
        if CharSets.all.keys.contains(p [1]){
            charset = CharSets.all [p [1]]!
        } else {
            charset = nil
        }
        objc_sync_exit(CharSets.allLocker)
        
        switch p [0] {
        case UInt8 (ascii: "("):
            ch = 0
        case UInt8 (ascii: ")"):
            ch = 1
        case UInt8 (ascii: "-"):
            ch = 1
        case UInt8 (ascii: "*"):
            ch = 2
        case UInt8 (ascii: "."):
            ch = 2
        case UInt8 (ascii: "+"):
            ch = 3
        case UInt8 (ascii: "/"):
            ch = 3
        default:
            return;
        }
        setgCharset (ch, charset: charset)
    }
    
    //
    // ESC # NUMBER
    //
    func cmdDoubleWidthSingleHeight ()
    {
        abort ()
    }
    
    //
    // dhtop
    //
    func cmdSetDoubleHeightTop ()
    {
        abort ()
    }
    
    // dhbot
    func cmdSetDoubleHeightBottom ()
    {
        abort ()
    }
    
    //
    // swsh
    //
    func cmdSingleWidthSingleHeight ()
    {
        abort ()
    }
    
    // ESC # 8
    func cmdScreenAlignmentPattern ()
    {
        let cell = CharData(attribute: curAttr.justColor(), char: "E")

        setCursor (col: 0, row: 0)
        for yOffset in 0..<rows {
            let rowN = buffer.y + buffer.yBase + yOffset
            buffer.lines [rowN].fill(with: cell)
            buffer.lines [rowN].isWrapped = false
        }
        updateFullScreen()
        setCursor(col: 0, row: 0)
    }
    
    //

    func cmdRestoreCursor (_ pars: [Int], _ collect: cstring) {
        // only plain CSI u is SCORC (restore cursor); the same final byte
        // carries the kitty keyboard protocol (CSI ? u query, CSI > flags u
        // push, CSI < flags u pop, CSI = flags ; mode u set), and executing
        // those as a restore teleports the cursor to whatever was last saved,
        // (0,0) when nothing ever was
        if collect != [] {
            cmdKittyKeyboard (pars, collect)
            return
        }
        buffer.x = min (buffer.savedX, cols - 1)
        // a resize since the save can leave the saved row off the screen
        buffer.y = min (max (buffer.savedY, 0), rows - 1)
        curAttr = buffer.savedAttr
        charset = buffer.savedCharset
        originMode = savedOriginMode
        marginMode = savedMarginMode
        wraparound = savedWraparound
        reverseWraparound = savedReverseWraparound
    }

    // kitty keyboard protocol flag management on the current screen's stack:
    //   CSI ? u             query, answered with CSI ? flags u
    //   CSI > flags u       push flags (flags defaults to 0)
    //   CSI < count u       pop count entries (count defaults to 1)
    //   CSI = flags ; mode u  alter the current entry (1=set, 2=or, 3=and-not)
    // clients detect support by the query answer arriving before the primary
    // DA response, which holds because both replies are produced in parse order
    func cmdKittyKeyboard (_ pars: [Int], _ collect: cstring) {
        func withActiveStack (_ body: (inout [Int]) -> ()) {
            if buffers?.isAlternateBuffer ?? false {
                body (&kittyKeyboardStackAlt)
            } else {
                body (&kittyKeyboardStackMain)
            }
        }

        switch collect.first {
        case UInt8 (ascii: "?"):
            sendResponse (cc.CSI, "?\(kittyKeyboardFlags)u")
        case UInt8 (ascii: ">"):
            let flags = (pars.first ?? 0) & Terminal.supportedKittyKeyboardFlags
            withActiveStack { stack in
                stack.append (flags)
                // bound runaway pushes the way kitty does: evict the oldest
                // pushed entry but keep the base entry at the bottom
                if stack.count > 32 {
                    stack.remove (at: 1)
                }
            }
        case UInt8 (ascii: "<"):
            let count = max (1, pars.first ?? 1)
            withActiveStack { stack in
                // the base entry of 0 stays so over-popping lands on defaults
                stack.removeLast (min (count, stack.count - 1))
            }
        case UInt8 (ascii: "="):
            let flags = (pars.first ?? 0) & Terminal.supportedKittyKeyboardFlags
            let mode = pars.count > 1 ? pars [1] : 1
            withActiveStack { stack in
                let current = stack.last ?? 0
                let updated: Int
                switch mode {
                case 2:
                    updated = current | flags
                case 3:
                    updated = current & ~flags
                default:
                    updated = flags
                }
                stack [stack.count - 1] = updated
            }
        default:
            log ("Unknown CSI u variant (collect=\(collect) pars=\(pars))")
        }
    }

    //
    // Validates optional arguments for top, left, bottom, right sent by various
    // escape sequences and returns validated top, left, bottom, right in our 0-based
    // internal coordinates
    //
    func getRectangleFromRequest (_ pars: ArraySlice<Int>) -> (top: Int, left: Int, bottom: Int, right: Int)?
    {
        let buffer = self.buffer
        let b = pars.startIndex
        var top = max (1, pars.count > 0 ? pars [b] : 1)
        var left = max (pars.count > 1 ? pars [b+1] : 1, 1)
        var bottom = pars.count > 2 ? pars [b+2] : -1
        var right = pars.count > 3 ? pars [b+3] : -1

        if bottom < 0 {
            bottom = rows
        }
        if right < 0 {
            right = cols
        }
        if right > cols {
            right = cols
        }
        if bottom > rows {
            bottom = rows
        }
        if originMode {
            top += buffer.scrollTop
            bottom += buffer.scrollTop
            left += buffer.marginLeft
            right += buffer.marginLeft
        }
        if top > bottom || left > right {
            return nil
        }
        //top = min (top, bottom)
        //left = min (left, right)
        let rowBound = rows-1
        let colBound = cols-1
        return (min (rowBound, top-1), min (colBound, left-1), min (rowBound, bottom-1), min (colBound, right-1))
    }
    
    //
    // Copy Rectangular Area (DECCRA), VT400 and up.
    // CSI Pts ; Pls ; Pbs ; Prs ; Pps ; Ptd ; Pld ; Ppd $ v
    //  Pts ; Pls ; Pbs ; Prs denotes the source rectangle.
    //  Pps denotes the source page.
    //  Ptd ; Pld denotes the target location.
    //  Ppd denotes the target page.
    func csiCopyRectangularArea (_ ipars: [Int], _ collect: cstring)
    {
        if collect == [36] {
            var pars: [Int] = []
            pars.append (ipars.count > 1 && ipars [0] != 0 ? ipars [0] : 1) // Pts default 1
            pars.append (ipars.count > 2 && ipars [1] != 0 ? ipars [1]: 1) // Pls default 1
            pars.append (ipars.count > 3 && ipars [2] != 0 ? ipars [2]: rows-1) // Pbs default to last line of page
            pars.append (ipars.count > 4 && ipars [3] != 0 ? ipars [3]: cols-1) // Prs defaults to last column
            pars.append (ipars.count > 5 && ipars [4] != 0 ? ipars [4]: 1) // Pps page source = 1
            pars.append (ipars.count > 6 && ipars [5] != 0 ? ipars [5]: 1) // Ptd default is 1
            pars.append (ipars.count > 7 && ipars [6] != 0 ? ipars [6]: 1) // Pld default is 1
            pars.append (ipars.count > 8 && ipars [7] != 0 ? ipars [7]: 1) // Ppd default is 1
            
            // We only support copying on the same page, and the page being 1
            if pars [4] == pars [7] && pars [4] == 1 {
                if let (top, left, bottom, right) = getRectangleFromRequest(pars [0...3]) {
                    let rowTarget = pars [5]-1
                    let colTarget = pars [6]-1
                    
                    // Block size
                    let columns = right-left+1
                    
                    let cright = min (cols-1, left + min (columns, cols-colTarget))
                    
                    var lines: [[CharData]] = []
                    for row in top...bottom {
                        let line = buffer.lines [row+buffer.yBase]
                        var lineCopy: [CharData] = []
                        for col in left...cright {
                            lineCopy.append(line [col])
                        }
                        lines.append(lineCopy)
                    }
                    
                    for row in 0...(bottom-top) {
                        if row+rowTarget >= buffer.rows {
                            break
                        }
                        let line = buffer.lines [row+rowTarget+buffer.yBase]
                        let lr = lines [row]
                        for col in 0..<(cright-left) {
                            if col >= buffer.cols {
                                break
                            }
                            line [colTarget+col] = lr [col]
                        }
                    }
                }
            }
        }
    }

    // CSI Ps x  Request Terminal Parameters (DECREQTPARM).
    // CSI Ps * x Select Attribute Change Extent (DECSACE), VT420 and up.
    // CSI Pc ; Pt ; Pl ; Pb ; Pr $ x Fill Rectangular Area (DECFRA), VT420 and up.
    func csiX (_ pars: [Int], _ collect: cstring)
    {
        if collect == [UInt8 (ascii: "$")] {
            // DECFRA
            if let (top, left, bottom, right) = getRectangleFromRequest(pars [1...]) {
                for row in top...bottom {
                    let line = buffer.lines [row+buffer.yBase]
                    for col in left...right {
                        line [col] = makeCharData(attribute: curAttr, char: Character (UnicodeScalar (pars [0]) ?? " "))
                    }
                }
            }
        } else {
            log ("Not implemented CSI x with collect: collect=\(collect) and pars=\(pars)")
        }
    }

    //
    // CSI # }   Pop video attributes from stack (XTPOPSGR), xterm.  Popping
    //           restores the video-attributes which were saved using XTPUSHSGR
    //           to their previous state.
    //
    // CSI Pm ' }
    //           Insert Ps Column(s) (default = 1) (DECIC), VT420 and up.
    //
    func csiCloseBrace (_ pars: [Int], _ collect: cstring)
    {
        if collect == [39 /* ' */] {
             // DECIC - Insert Column
            let n = pars.count > 0 ? max (pars [0],1) : 1
            let buffer = self.buffer
            
            if marginMode && buffer.x < buffer.marginLeft || buffer.x > buffer.marginRight {
                return
            }
            
            for row in buffer.scrollTop...buffer.scrollBottom {
                let line = buffer.lines [row+buffer.yBase]
                line.insertCells(pos: buffer.x, n: n, rightMargin: marginMode ? buffer.marginRight : cols-1, fillData: buffer.getNullCell())
                line.isWrapped = false
            }
            return
        } else {
            log ("CSI # } not implemented- XTPOPSGR with \(pars)")
        }
    }
    
    // Required by the test suite
    // CSI Pi ; Pg ; Pt ; Pl ; Pb ; Pr * y
    // Request Checksum of Rectangular Area (DECRQCRA), VT420 and up.
    // Response is
    // DCS Pi ! ~ x x x x ST
    //   Pi is the request id.
    //   Pg is the page number.
    //   Pt ; Pl ; Pb ; Pr denotes the rectangle.
    //   The x's are hexadecimal digits 0-9 and A-F.
    func cmdDECRQCRA (_ pars: [Int], _ collect: cstring)
    {
        var checksum: UInt32 = 0
        let rid = pars.count > 0 ? pars [0] : 1
        let _ = pars.count > 1 ? pars [1] : 0
        var result = "0000"
        if tdel.isProcessTrusted(source: self) && pars.count > 2 {
            if let (top, left, bottom, right) = getRectangleFromRequest(pars [2...]) {
                for row in top...bottom {
                    let line = buffer.lines [row+buffer.yBase]
                    for col in left...right {
                        let cd = line [col]
                        let ch = cd.code == 0 ? " " : cd.getCharacter(graphemes)
                        
                        for scalar in ch.unicodeScalars {
                            checksum += scalar.value
                        }
                    }
                }
            }
            result = String(format: "%04x", checksum)
        }
        sendResponse (cc.DCS, "\(rid)!~\(result)", cc.ST)
    }

    // Dispatcher for CSI .* z commands
    func csiZ (_ pars: [Int], _ collect: cstring)
    {
        switch collect {
        case [UInt8 (ascii: "$")]:
            cmdDECERA (pars)
        case [UInt8 (ascii: "'")]:
            // Enable Locator Reporting (DECELR).
            // Valid values for the first parameter:
            //   Ps = 0  ⇒  Locator disabled (default).
            //   Ps = 1  ⇒  Locator enabled.
            //   Ps = 2  ⇒  Locator enabled for one report, then disabled.
            // The second parameter specifies the coordinate unit for locator
            // reports.
            // Valid values for the second parameter:
            //   Pu = 0  or omitted ⇒  default to character cells.
            //   Pu = 1  ⇐  device physical pixels.
            //   Pu = 2  ⇐  character cells.
            print ("TODO: Enable Locator Reporting (DECELR)")
        default:
            break
        }
    }
    
    // DECERA - Erase Rectangular Area
    // CSI Pt ; Pl ; Pb ; Pr ; $ z
    func cmdDECERA (_ pars: [Int])
    {
        if let (top, left, bottom, right) = getRectangleFromRequest(pars [0...]) {
            for row in top...bottom {
                let line = buffer.lines [row+buffer.yBase]
                for col in left...right {
                    line [col] = CharData(attribute: curAttr, char: " ", size: 1)
                }
            }
        }
    }

    // Dispatches to DECSERA or XTPUSHSGR
    func csiOpenBrace (_ pars: [Int], _ collect: cstring)
    {
        if collect == [UInt8 (ascii: "$")] {
            cmdSelectiveEraseRectangularArea (pars)
        } else {
            log ("CSI # { not implemented - XTPUSHSGR with \(pars)")
        }
    }
    
    // Push video attributes onto stack (XTPUSHSGR), xterm.
    func cmdPushSg (_ pars: [Int])
    {
        
    }
    
    // DECSERA - Selective Erase Rectangular Area
    // CSI Pt ; Pl ; Pb ; Pr ; $ {
    func cmdSelectiveEraseRectangularArea (_ pars: [Int])
    {
        if let (top, left, bottom, right) = getRectangleFromRequest(pars [0...]) {
            for row in top...bottom {
                let line = buffer.lines [row+buffer.yBase]
                for col in left...right {
                    var cd = line [col]
                    cd.setValue(char: " ", size: 1, graphemes: graphemes)
                    line [col] = cd
                }
            }
        }
    }
    /**
     * Commands send to the `windowCommand` delegate for the front-end to implement capabilities
     * on behalf of the client.  The expected return strings in some of these enumeration values is documented
     * below.   Returns are only expected for the enum values that start with the prefix `report`
     */
    public enum WindowManipulationCommand {
        /// Raised when the backend should deiconify a window, no return expected
        case deiconifyWindow
        /// Raised when the backend should iconify  a window, no return expected
        case iconifyWindow
        /// Raised when the client would like the window to be moved to the x,y position int he screen, not return expected
        case moveWindowTo(x: Int, y: Int)
        /// Raised when the client would like the window to be resized to the specified widht and heigh in pixels, not return expected
        case resizeWindowTo(width: Int, height: Int)
        /// Raised to bring the terminal to the front
        case bringToFront
        /// Send the terminal to the back if possible
        case sendToBack
        /// Trigger a terminal refresh
        case refreshWindow
        /// Request that the size of the terminal be changed to the specified cols and rows
        case resizeTo(cols: Int, rows: Int)
        case restoreMaximizedWindow
        /// Attempt to maximize the window
        case maximizeWindow
        /// Attempt to maximize the window vertically
        case maximizeWindowVertically
        /// Attempt to maximize the window horizontally
        case maximizeWindowHorizontally
        case undoFullScreen
        case switchToFullScreen
        case toggleFullScreen
        case reportTerminalState
        case reportTerminalPosition
        case reportTextAreaPosition
        case reporttextAreaPixelDimension
        case reportSizeOfScreenInPixels
        case reportCellSizeInPixels
        case reportTextAreaCharacters
        case reportScreenSizeCharacters
        case reportIconLabel
        case reportWindowTitle
        case resizeTo (lines: Int)
    }

    // Dispatches to
    func csit (_ pars: [Int], _ collect: cstring)
    {
        switch collect {
        case []:
            cmdWindowOptions(pars)
        case [UInt8 (ascii: ">")]:
            cmdXtermTitleModeSet(pars)
        default:
            log ("Unhandled csiT \(collect)")
        }
    }
    
    func cmdXtermTitleModeSet (_ pars: [Int])
    {
        // Use the windowTextEncoding type
        for par in pars {
            switch par {
            case 0:
                // Set window/icon labels using hexadecimal.
                xtermTitleSetHex = true
                break
            case 1:
                // Query window/icon labels using hexadecimal.
                xtermTitleQueryHex = true
                break
            case 2:
                // Set window/icon labels using UTF-8.
                xtermTitleSetUtf = true
                break
            case 3:
                // Query window/icon labels using UTF-8.
                xtermTitleQueryUtf = true
                break
            default:
                break
            }
        }
    }
    
    func cmdXtermTitleModeReset (_ pars: [Int])
    {
        // Use the windowTextEncoding type
        for par in pars {
            switch par {
            case 0:
                // Do not set window/icon labels using hexadecimal.
                xtermTitleSetHex = false
                break
            case 1:
                // Do not query window/icon labels using hexadecimal
                xtermTitleQueryHex = false
                break
            case 2:
                // Do not set window/icon labels using UTF-8.
                xtermTitleSetUtf = false
                break
            case 3:
                // Do not query window/icon labels using UTF-8.
                xtermTitleQueryUtf = false
                break
            default:
                break
            }
        }
    }

    //
    // CSI Ps ; Ps ; Ps t - Various window manipulations and reports (xterm)
    // See https://invisible-island.net/xterm/ctlseqs/ctlseqs.html for a full
    // list of commans for this escape sequence
    func cmdWindowOptions (_ pars: [Int])
    {
        switch pars {
        case [1]:
            tdel.windowCommand(source: self, command: .deiconifyWindow)
        case [2]:
            tdel.windowCommand(source: self, command: .iconifyWindow)
        case _ where pars.count == 3 && pars.first == 3:
            tdel.windowCommand(source: self, command: .moveWindowTo(x: pars [1], y: pars[2]))
        case _ where pars.count == 3 && pars.first == 4:
            tdel.windowCommand(source: self, command: .moveWindowTo(x: pars [1], y: pars[2]))
        case [5]:
            tdel.windowCommand(source: self, command: .bringToFront)
        case [6]:
            tdel.windowCommand(source: self, command: .sendToBack)
        case [7]:
            tdel.windowCommand(source: self, command: .refreshWindow)
        case _ where pars.count == 3 && pars.first == 8:
            tdel.windowCommand(source: self, command: .resizeTo(cols: pars [1], rows: pars [2]))
        case [9, 0]:
            tdel.windowCommand(source: self, command: .restoreMaximizedWindow)
        case [9, 1]:
            tdel.windowCommand(source: self, command: .maximizeWindow)
        case [9, 2]:
            tdel.windowCommand(source: self, command: .maximizeWindowVertically)
        case [9, 3]:
            tdel.windowCommand(source: self, command: .maximizeWindowHorizontally)
        case [10, 0]:
            tdel.windowCommand(source: self, command: .undoFullScreen)
        case [10, 1]:
            tdel.windowCommand(source: self, command: .switchToFullScreen)
        case [10, 2]:
            tdel.windowCommand(source: self, command: .toggleFullScreen)
        // the geometry reports below can only be answered by the front-end: the
        // engine knows the grid but nothing about the pixels it is drawn with.
        // where the front-end has no answer we stay silent rather than invent
        // one, for the same reason DECRQM does: a made-up size makes a client
        // place images and pixel mouse coordinates wrong, which is worse than
        // it falling back to the size in characters it can still ask for.
        case [14]: // report text area size in pixels
            if let r = tdel.windowCommand(source: self, command: .reporttextAreaPixelDimension) {
                sendResponse(r)
            }
        case [15]: // report screen size in pixels
            if let r = tdel.windowCommand(source: self, command: .reportSizeOfScreenInPixels) {
                sendResponse(r)
            }
        case [16]: // report cell size in pixels
            if let r = tdel.windowCommand(source: self, command: .reportCellSizeInPixels) {
                sendResponse(r)
            }
        case [18]: // report text area size in characters
            if let r = tdel.windowCommand(source: self, command: .reportTextAreaCharacters) {
                sendResponse(r)
            } else {
                sendResponse(cc.CSI, "8;\(rows);\(cols)t")
            }
        case [19]: // report screen size in characters
            if let r = tdel.windowCommand(source: self, command: .reportScreenSizeCharacters) {
                sendResponse(r)
            }
        case [20]:
            // Do not report the actual title back, as it can be exploited,
            // https://marc.info/?l=bugtraq&m=104612710031920&w=2
            sendResponse (cc.OSC, "L", cc.ST)
        case [21]:
            // Do not report the actual content of the title back, as it can be exploited,
            // https://marc.info/?l=bugtraq&m=104612710031920&w=2
            sendResponse (cc.OSC, "l", cc.ST)
        case [22, 0]:
            terminalTitleStack = terminalTitleStack + [terminalTitle]
            terminalIconStack = terminalIconStack + [iconTitle]
        case [22, 1]:
            terminalIconStack = terminalIconStack + [iconTitle]
        case [22, 2]:
            terminalTitleStack = terminalTitleStack + [terminalTitle]
        case [23, 0]:
            if let nt = terminalTitleStack.last {
                terminalTitleStack = terminalTitleStack.dropLast()
                setTitle(text: nt)
            }
            if let nt = terminalIconStack.last {
                terminalIconStack = terminalIconStack.dropLast()
                setIconTitle(text: nt)
            }
        case [23, 1]:
            if let nt = terminalTitleStack.last {
                terminalTitleStack = terminalTitleStack.dropLast()
                setTitle(text: nt)
            }
        case [23, 2]:
            if let nt = terminalIconStack.last {
                terminalIconStack = terminalIconStack.dropLast()
                setIconTitle(text: nt)
            }

        default:
            log ("Unhandled Window command: \(pars)")
            break
        }
    }

    func cmdSetMargins (_ pars: [Int], _ collect: cstring)
    {
        var left = min (cols-1, max (0, (pars.count > 0 ? pars[0] : 1) - 1))
        let right = min (cols-1, max (0, (pars.count > 1 ? pars [1] : cols) - 1))

        left = min (left, right)
        buffer.marginLeft = left
        buffer.marginRight = right
    }
    
    //
    //  CSI s (sometimes, if the margin mode is false)
    //  ESC 7
    //   Save cursor (ANSI.SYS).
    //
    func cmdSaveCursor (_ pars: [Int], _ collect: cstring) {
        buffer.savedX = buffer.x
        buffer.savedY = buffer.y
        buffer.savedAttr = curAttr
        buffer.savedCharset = charset
        savedWraparound = wraparound
        savedOriginMode = originMode
        savedMarginMode = marginMode
        savedReverseWraparound = reverseWraparound
    }

    //
    // CSI Ps ; Ps r
    //   Set Scrolling Region [top;bottom] (default = full size of window) (DECSTBM).
    // CSI ? Pm r
    //
    func cmdSetScrollRegion (_ pars: [Int], _ collect: cstring)
    {
        if collect != [] {
            return
        }
        let buffer = self.buffer
        let top = pars.count > 0 ? max (pars [0] - 1, 0) : 0
        var bottom = rows
        if pars.count > 1 {
            // bottom = 0 means "bottom of the screen"
            let p = pars [1]
            if p != 0 {
                bottom = min (pars [1], rows)
            }
        }
        // normalize
        bottom -= 1

        // only set the scroll region if top < bottom
        if top < bottom {
            buffer.scrollBottom = bottom
            buffer.scrollTop = top
        }
        setCursor(col: 0, row: 0)
    }

    func setCursorStyle (_ style: CursorStyle)
    {
        if options.cursorStyle != style {
            tdel.cursorStyleChanged(source: self, newStyle: style)
            options.cursorStyle = style
        }
    }
    
    //
    // CSI Ps SP q  Set cursor style (DECSCUSR, VT520).
    //   Ps = 0  -> blinking block.
    //   Ps = 1  -> blinking block (default).
    //   Ps = 2  -> steady block.
    //   Ps = 3  -> blinking underline.
    //   Ps = 4  -> steady underline.
    //   Ps = 5  -> blinking bar (xterm).
    //   Ps = 6  -> steady bar (xterm).
    //
    // Dispatcher for CSI .* q commands
    func csiQ (_ pars: [Int], _ collect: cstring)
    {
        if collect == [UInt8 (ascii: ">")] {
            cmdReportVersion (pars)
        } else {
            cmdSetCursorStyle (pars, collect)
        }
    }

    // XTVERSION - report terminal name and version, xterm.
    // CSI > Ps q, answered with DCS > | text ST
    //
    // only answered when the embedder supplied options.xtversion, since claiming
    // an identity we cannot back up is worse than staying quiet.  tmux matches
    // this reply against a list of terminals it knows and turns on features for
    // them, so the name has to stay stable once something depends on it.
    func cmdReportVersion (_ pars: [Int])
    {
        guard pars.isEmpty || pars [0] == 0, let version = options.xtversion else {
            return
        }
        sendResponse (cc.DCS, ">|\(version)", cc.ST)
    }

    func cmdSetCursorStyle (_ pars: [Int], _ collect: cstring)
    {
        if (collect != [32]){ /* space */
            return
        }
        let p = max (pars.count == 0 ? 1 : pars [0], 1)
        switch (p) {
        case 1:
            setCursorStyle (.blinkBlock)
        case 2:
            setCursorStyle (.steadyBlock)
        case 3:
            setCursorStyle (.blinkUnderline)
        case 4:
            setCursorStyle (.steadyUnderline)
        case 5:
            setCursorStyle (.blinkingBar)
        case 6:
            setCursorStyle (.steadyBar)
        default:
            break;
        }
    }

    //
    // Proxy for various CSI .* p commands
    func csiPHandler (_ pars: [Int], _ collect: cstring)
    {
        switch collect {
        case [UInt8 (ascii: "!")]:
            cmdSoftReset ()
        case [UInt8 (ascii: "\"")]:
            cmdSetConformanceLevel (pars, collect)
        case [UInt8 (ascii: "?"), UInt8 (ascii: "$")]:
            cmdRequestPrivateMode (pars)
        default:
            ()
            // log ("Unhandled CSI \(String (cString: collect)) with pars=\(pars)")
        }
    }

    // DECRQM - Request DEC Private Mode
    // CSI ? Ps $ p, answered with CSI ? Ps ; Pv $ y where Pv is
    //   0 = not recognized, 1 = set, 2 = reset, 3 = permanently set, 4 = permanently reset.
    //
    // we deliberately answer only for modes we track, and stay silent otherwise.
    // reporting 0 for everything else would be worse than silence: we do support
    // several private modes (bracketed paste, alt screen, mouse reporting) without
    // tracking them here, and telling a client they are unrecognized would make it
    // turn off features that actually work.
    func cmdRequestPrivateMode (_ pars: [Int])
    {
        guard let mode = pars.first else { return }
        let value: Int
        switch mode {
        case 1004:
            // focus events, see sendFocusChange
            value = sendFocus ? 1 : 2
        case 2026:
            // synchronized output, see setMode/resetMode
            value = synchronizedOutputMode ? 1 : 2
        default:
            return
        }
        sendResponse (cc.CSI, "?\(mode);\(value)$y")
    }

    // CSI Pl ; Pc " p
    // Set conformance level (DECSCL), VT220 and up
    func cmdSetConformanceLevel (_ pars: [Int], _ collect: cstring)
    {
        if pars.count > 0 {
            let level = pars [0]
            switch level {
            case 61:
                conformance = .vt100
                cc.send8bit = false
            case 62:
                conformance = .vt200
            case 63:
                conformance = .vt300
            case 64:
                conformance = .vt400
            case 65:
                conformance = .vt500
            default:
                conformance = .vt500
            }
        }
        if pars.count > 1 && conformance != .vt100 {
            switch pars [1] {
            case 0:
                cc.send8bit = true
            case 2:
                cc.send8bit = true
            default:
                cc.send8bit = false
            }
        }
    }
    
    //
    // http://vt100.net/docs/vt220-rm/table4-10.html
    //
    /* ! - CSI ! p   Soft terminal reset (DECSTR). */
    func cmdSoftReset ()
    {
        cursorHidden = false
        insertMode = false
        originMode = false

        savedWraparound = false
        savedOriginMode = false
        savedMarginMode = false
        reverseWraparound = false
        savedReverseWraparound = false
        wraparound = true  // defaults: xterm - true, vt100 - false
        kittyKeyboardStackMain = [0]
        kittyKeyboardStackAlt = [0]
        modifyOtherKeys = 0
        applicationKeypad = false
        syncScrollArea ()
        applicationCursor = false
        buffer.scrollTop = 0
        buffer.scrollBottom = rows - 1
        curAttr = CharData.defaultAttr
        buffer.savedAttr = CharData.defaultAttr
        buffer.savedY = 0
        buffer.savedX = 0
        buffer.savedCharset = CharSets.defaultCharset
        buffer.marginRight = cols-1
        buffer.marginLeft = 0
        charset = nil
        setgLevel (0)
        conformance = .vt500
        currentHyperlink = nil
        lineFeedMode = options.convertEol
        resetAllColors()
        tdel.showCursor(source: self)
        // MIGUEL TODO:
        // TODO: audit any new variables, those in setup might be useful
    }

    /// Performs a terminal soft-reset, the equivalent of the DECSTR sequence
    /// For a full reset see `resetToInitialState`
    public func softReset ()
    {
        cmdSoftReset()
    }

#if DEBUG
    /// dumps all terminal modes and properties for debugging
    public func debugDumpModes() {
        let (curX, curY) = getCursorLocation()
        let altBuffer = buffers!.isAlternateBuffer

        print("===== TERMINAL MODES & PROPERTIES =====")
        print("dimensions: \(cols)x\(rows)")
        print("cursor: (\(curX), \(curY)), hidden=\(cursorHidden), blink=\(cursorBlink)")
        print("alternate buffer: \(altBuffer)")
        print("scroll region: top=\(buffer.scrollTop), bottom=\(buffer.scrollBottom)")
        print("margins: left=\(buffer.marginLeft), right=\(buffer.marginRight), marginMode=\(marginMode)")
        print("yBase=\(buffer.yBase), yDisp=\(buffer.yDisp), linesTop=\(buffer.linesTop)")

        print("--- DEC modes ---")
        print("applicationCursor (DECCKM): \(applicationCursor)")
        print("applicationKeypad (DECNKM): \(applicationKeypad)")
        print("originMode (DECOM): \(originMode)")
        print("wraparound (DECAWM): \(wraparound)")
        print("reverseWraparound: \(reverseWraparound)")
        print("insertMode (IRM): \(insertMode)")
        print("lineFeedMode (LNM): \(lineFeedMode)")
        print("allow80To132 (DECCOLM): \(allow80To132)")
        print("bracketedPasteMode: \(bracketedPasteMode)")
        print("synchronizedOutputMode: \(synchronizedOutputMode)")
        print("sendFocus: \(sendFocus)")

        print("--- mouse ---")
        print("mouseMode: \(mouseMode)")
        print("mouseProtocol: \(mouseProtocol)")

        print("--- keyboard ---")
        print("conformance: \(conformance)")
        print("kittyKeyboardFlags: \(kittyKeyboardFlags) (main stack: \(kittyKeyboardStackMain), alt stack: \(kittyKeyboardStackAlt))")
        print("modifyOtherKeys: \(modifyOtherKeys)")

        print("--- charset ---")
        print("gLevel: \(gLevel), gcharset: \(gcharset), charset: \(charset?.description ?? "nil")")

        print("--- colors ---")
        print("foreground: \(foregroundColor), background: \(backgroundColor)")
        print("curAttr: fg=\(curAttr.fg), bg=\(curAttr.bg), style=\(curAttr.style)")

        // sample cell attributes at a few key positions
        print("--- cell attributes ---")
        for row in [0, rows/2, rows - 1] {
            for col in [0, cols - 1] {
                if let cd = getCharData(col: col, row: row) {
                    print("row[\(row)] col[\(col)]: fg=\(cd.attribute.fg), bg=\(cd.attribute.bg), style=\(cd.attribute.style), ch=\(cd.code == 0 ? "NUL" : String(cd.getCharacter(graphemes)))")
                }
            }
        }

        print("--- host info ---")
        print("hostCurrentDirectory: \(hostCurrentDirectory ?? "nil")")
        print("hostCurrentDocument: \(hostCurrentDocument ?? "nil")")
        print("tmuxCommandMode: \(tmuxCommandMode)")

        // dump visible content as text for comparison
        print("--- visible content ---")
        for row in 0..<rows {
            var line = ""
            for col in 0..<cols {
                if let ch = getCharacter(col: col, row: row) {
                    line.append(ch)
                } else {
                    line.append(" ")
                }
            }
            // trim trailing spaces for readability
            let trimmed = line.replacingOccurrences(of: "\\s+$", with: "", options: .regularExpression)
            print("[\(String(format: "%02d", row))] \(trimmed)")
        }
        print("========================================")
        // check if mc's F-key bar is on the last row
        let lastContent = lastRowContent()
        let mcFills = lastContent.contains("Help") || lastContent.contains("Menu")
        print("mc fills terminal: \(mcFills ? "YES" : "NO") — last row: '\(lastContent.prefix(60))'")
    }

    /// checks whether the last visible row has non-blank content,
    /// returns the content of the last row (trimmed) for logging
    public func lastRowContent() -> String {
        let lastRow = rows - 1
        var result = ""
        for col in 0..<cols {
            if let c = getCharacter(col: col, row: lastRow) {
                result.append(c)
            }
        }
        return result.replacingOccurrences(of: "\\s+$", with: "", options: .regularExpression)
    }
#endif

    //
    // CSI Ps n  Device Status Report (DSR).
    //     Ps = 5  -> Status Report.  Result (``OK'') is
    //   CSI 0 n
    //     Ps = 6  -> Report Cursor Position (CPR) [row;column].
    //   Result is
    //   CSI r ; c R
    // CSI ? Ps n
    //   Device Status Report (DSR, DEC-specific).
    //     Ps = 6  -> Report Cursor Position (CPR) [row;column] as CSI
    //     ? r ; c R (assumes page is zero).
    //     Ps = 1 5  -> Report Printer status as CSI ? 1 0  n  (ready).
    //     or CSI ? 1 1  n  (not ready).
    //     Ps = 2 5  -> Report UDK status as CSI ? 2 0  n  (unlocked)
    //     or CSI ? 2 1  n  (locked).
    //     Ps = 2 6  -> Report Keyboard status as
    //   CSI ? 2 7  ;  1  ;  0  ;  0  n  (North American).
    //   The last two parameters apply to VT400 & up, and denote key-
    //   board ready and LK01 respectively.
    //     Ps = 5 3  -> Report Locator status as
    //   CSI ? 5 3  n  Locator available, if compiled-in, or
    //   CSI ? 5 0  n  No Locator, if not.
    //
    func cmdDeviceStatus (_ pars: [Int], _ collect: cstring)
    {
        let buffer = self.buffer
        if collect.count == 0 {
            switch (pars [0]) {
            case 5:
                // status report
                sendResponse (cc.CSI, "0n")
            case 6:
                // cursor position
                let y = max (1, buffer.y + 1 - (originMode ? buffer.scrollTop : 0))
                
                // Need the max, because the cursor could be before the leftMargin
                let x = max (1, buffer.x + 1 - (originMode ? buffer.marginLeft : 0))
                sendResponse (cc.CSI, "\(y);\(x)R")
            default:
                break;
            }
        } else if (collect == [UInt8 (ascii: "?")]) {
            // modern xterm doesnt seem to
            // respond to any of these except ?6, 6, and 5
            switch pars [0] {
            case 6:
                // cursor position
                let y = buffer.y + 1 - (originMode ? buffer.scrollTop : 0)
                // Need the max, because the cursor could be before the leftMargin
                let x = max (1, buffer.x + 1  - (usingMargins () ? buffer.marginLeft : 0))
                sendResponse (cc.CSI, "?\(y);\(x);1R")
            case 15:
                // Request printer status report, we respond "We are ready"
                sendResponse(cc.CSI, "?10n")
                break;
            case 25:
                // We respond "User defined keys are locked"
                sendResponse(cc.CSI, "?21n")
                break;
            case 26:
                // Requests keyboard type
                // We respond "American keyboard", TODO: worth plugging something else?  Mac perhaps?
                sendResponse(cc.CSI, "?27;1;0;0n")
    
                break;
            case 53:
                // TODO: no dec locator/mouse
                // this.handler(C0.ESC + '[?50n');
                break;
            case 55:
                // Request locator status
                sendResponse(cc.CSI, "?53n")
            case 56:
                // What kind of locator we have, we reply mouse, but perhaps on iOS we should respond something else
                sendResponse(cc.CSI, "?57;1n")
            case 62:
                // Macro space report
                sendResponse(cc.CSI, "0*{")
            case 63:
                // Requests checksum of macros, we return 0
                let id = pars.count > 1 ? pars [1] : 0
                sendResponse(cc.DCS, "\(id)!~0000", cc.ST)
            case 75:
                // Data integrity report, no issues:
                sendResponse (cc.CSI, "?70n")
            case 85:
                // Multiple session status, we reply single session
                sendResponse (cc.CSI, "?83n")
            default:
                break
            }
        }
    }

    // XTMODKEYS, CSI > Pp ; Pv m. only resource 4, modifyOtherKeys, is kept,
    // and a missing value resets it the way xterm does. tmux sends
    // CSI > 4 ; 2 m when it attaches to a terminal with the extkeys feature
    // and CSI > 4 m when it leaves
    func cmdSetModifyKeys (_ pars: [Int])
    {
        guard pars.first == 4 else {
            return
        }
        modifyOtherKeys = pars.count > 1 ? max (0, pars [1]) : 0
    }

    //
    // CSI Pm m  Character Attributes (SGR).
    //     Ps = 0  -> Normal (default).
    //     Ps = 1  -> Bold.
    //     Ps = 2  -> Faint, decreased intensity (ISO 6429).
    //     Ps = 4  -> Underlined.
    //     Ps = 5  -> Blink (appears as Bold).
    //     Ps = 7  -> Inverse.
    //     Ps = 8  -> Invisible, i.e., hidden (VT300).
    //     Ps = 9  -> Crossed out character
    //     Ps = 2 2  -> Normal (neither bold nor faint).
    //     Ps = 2 4  -> Not underlined.
    //     Ps = 2 5  -> Steady (not blinking).
    //     Ps = 2 7  -> Positive (not inverse).
    //     Ps = 2 8  -> Visible, i.e., not hidden (VT300).
    //     Ps = 2 9  -> Not crossed out
    //     Ps = 3 0  -> Set foreground color to Black.
    //     Ps = 3 1  -> Set foreground color to Red.
    //     Ps = 3 2  -> Set foreground color to Green.
    //     Ps = 3 3  -> Set foreground color to Yellow.
    //     Ps = 3 4  -> Set foreground color to Blue.
    //     Ps = 3 5  -> Set foreground color to Magenta.
    //     Ps = 3 6  -> Set foreground color to Cyan.
    //     Ps = 3 7  -> Set foreground color to White.
    //     Ps = 3 9  -> Set foreground color to default (original).
    //     Ps = 4 0  -> Set background color to Black.
    //     Ps = 4 1  -> Set background color to Red.
    //     Ps = 4 2  -> Set background color to Green.
    //     Ps = 4 3  -> Set background color to Yellow.
    //     Ps = 4 4  -> Set background color to Blue.
    //     Ps = 4 5  -> Set background color to Magenta.
    //     Ps = 4 6  -> Set background color to Cyan.
    //     Ps = 4 7  -> Set background color to White.
    //     Ps = 4 9  -> Set background color to default (original).
    //
    //   If 16-color support is compiled, the following apply.  Assume
    //   that xterm's resources are set so that the ISO color codes are
    //   the first 8 of a set of 16.  Then the aixterm colors are the
    //   bright versions of the ISO colors:
    //     Ps = 9 0  -> Set foreground color to Black.
    //     Ps = 9 1  -> Set foreground color to Red.
    //     Ps = 9 2  -> Set foreground color to Green.
    //     Ps = 9 3  -> Set foreground color to Yellow.
    //     Ps = 9 4  -> Set foreground color to Blue.
    //     Ps = 9 5  -> Set foreground color to Magenta.
    //     Ps = 9 6  -> Set foreground color to Cyan.
    //     Ps = 9 7  -> Set foreground color to White.
    //     Ps = 1 0 0  -> Set background color to Black.
    //     Ps = 1 0 1  -> Set background color to Red.
    //     Ps = 1 0 2  -> Set background color to Green.
    //     Ps = 1 0 3  -> Set background color to Yellow.
    //     Ps = 1 0 4  -> Set background color to Blue.
    //     Ps = 1 0 5  -> Set background color to Magenta.
    //     Ps = 1 0 6  -> Set background color to Cyan.
    //     Ps = 1 0 7  -> Set background color to White.
    //
    //   If xterm is compiled with the 16-color support disabled, it
    //   supports the following, from rxvt:
    //     Ps = 1 0 0  -> Set foreground and background color to
    //     default.
    //
    //   If 88- or 256-color support is compiled, the following apply.
    //     Ps = 3 8  ; 5  ; Ps -> Set foreground color to the second
    //     Ps.
    //     Ps = 4 8  ; 5  ; Ps -> Set background color to the second
    //     Ps.
    //
    func cmdCharAttributes (_ pars: [Int], _ collect: cstring)
    {
        // a collect prefix means XTMODKEYS/XTQMODKEYS (CSI > Pm m, CSI ? Pm m),
        // not SGR; applying those as attributes turns key-modifier probes into
        // stray underline/color state
        if collect != [] {
            if collect == [UInt8 (ascii: ">")] {
                cmdSetModifyKeys (pars)
            }
            return
        }
        // Optimize a single SGR0.
        if pars.count == 1 && pars [0] == 0 {
            curAttr = CharData.defaultAttr
            return;
        }

        let parCount = pars.count
        //let empty = CharacterStyle (attribute: 0)
        var style = curAttr.style
        var fg = curAttr.fg
        var bg = curAttr.bg
        var underlineColorIndex = curAttr.underlineColorIndex
        let def = CharData.defaultAttr

        var i = 0
        while i < parCount {
            var p = pars [i]
            switch p {
            case 0:
                // default
                style = def.style
                fg = def.fg
                bg = def.bg
                underlineColorIndex = def.underlineColorIndex
            case 1:
                // bold text
                style = [style, .bold]
            case 2:
                // dimmed text
                style = [style, .dim]
            case 3:
                // italic text
                style = [style, .italic]
            case 4:
                // underlined text
                style = [style, .underline]
            case 5:
                // blink
                style = [style, .blink]
            case 7:
                // inverse and positive
                // test with: echo -e '\e[31m\e[42mhello\e[7mworld\e[27mhi\e[m'
                style = [style, .inverse]
            case 8:
                // invisible
                style = [style, .invisible]
            case 9:
                style = [style, .crossedOut]
            case 21:
                // double underline
                break
            case 22:
                // not bold nor faint
                style.remove (.bold)
                style.remove (.dim)
            case 23:
                // not italic
                style.remove (.italic)
            case 24:
                // not underlined
                style.remove (.underline)
            case 25:
                // not blink
                style.remove (.blink)
            case 27:
                // not inverse
                style.remove (.inverse)
            case 28:
                // not invisible
                style.remove (.invisible)
            case 29:
                // not crossed out
                style.remove (.crossedOut)
            case 30...37:
                // fg color 8
                fg = Attribute.Color.ansi256(code: UInt8(p - 30))
            case 38:
                // Extended Foreground colors
                if i+1 < parCount {
                    switch pars [i+1] {
                    case 2: // RGB color
                        if i+4 < parCount {
                            fg = Attribute.Color.trueColor(
                                  red: UInt8(min (pars [i+2], 255)),
                                green: UInt8(min (pars [i+3], 255)),
                                 blue: UInt8(min (pars [i+4], 255)))
                        }
                        i += 4
                        break
                        
                    case 3: // CMY color - not supported
                        break
                        
                    case 4: // CMYK color - not supported
                        break
                        
                    case 5: // indexed color
                        if i+2 < parCount {
                            fg = Attribute.Color.ansi256(code: UInt8 (min (255, pars [i+2])))
                            i += 1
                        }
                        i += 1
                        
                    default:
                        break
                    }
                }
                
            case 39:
                // reset fg
                fg = CharData.defaultAttr.fg
            case 40...47:
                // bg color 8
                bg = Attribute.Color.ansi256(code: UInt8(p - 40))
            case 48:
                // Extended Background colors
                if i+1 < parCount {
                    // bg color 256
                    switch pars [i+1] {
                    case 2: // RGB color
                        if i+4 < parCount {
                            bg = Attribute.Color.trueColor(
                                red:   UInt8(min (255, pars [i+2])),
                                green: UInt8(min (255, pars [i+3])),
                                blue:  UInt8(min (255, pars [i+4])))
                        }
                        i += 4
                        break
                        
                    case 3: // CMY color - not supported
                        break
                        
                    case 4: // CMYK color - not supported
                        break
                        
                    case 5: // indexed color
                        if i+2 < parCount {
                            bg = Attribute.Color.ansi256(code: UInt8 (min (255, pars [i+2])))
                            i += 1
                        }
                        i += 1

                    default:
                        break
                    }
                }
            case 49:
                // reset bg
                bg = CharData.defaultAttr.bg
                
            case 58:
                // underline colour, which kitty placeholders use for the placement id;
                // its sub-parameters are consumed like those of 38 and 48, as running
                // them as SGRs would apply 2 (dim) and 0 (reset) from 58;2;0;0;7
                if i+1 < parCount {
                    switch pars [i+1] {
                    case 2: // RGB color
                        if i+4 < parCount {
                            underlineColorIndex = underlineColors.intern (Attribute.Color.trueColor(
                                red:   UInt8(min (255, pars [i+2])),
                                green: UInt8(min (255, pars [i+3])),
                                blue:  UInt8(min (255, pars [i+4]))))
                        }
                        i += 4

                    case 5: // indexed color
                        if i+2 < parCount {
                            underlineColorIndex = underlineColors.intern (Attribute.Color.ansi256(code: UInt8 (min (255, pars [i+2]))))
                            i += 1
                        }
                        i += 1

                    default:
                        break
                    }
                }

            case 59:
                // default underline color
                underlineColorIndex = def.underlineColorIndex

            case 90...97:
                // fg color 16
                p += 8
                fg = Attribute.Color.ansi256(code: UInt8(p - 90))
            case 100...107:
                // bg color 16
                p += 8;
                bg = Attribute.Color.ansi256(code: UInt8(p - 100))
            default:
                log ("Unknown SGR attribute: \(p) \(pars)")
            }
            i += 1
        }
        curAttr = Attribute(fg: fg, bg: bg, style: style, underlineColorIndex: underlineColorIndex)
    }

    //
    //CSI Pm l  Reset Mode (RM).
    //    Ps = 2  -> Keyboard Action Mode (AM).
    //    Ps = 4  -> Replace Mode (IRM).
    //    Ps = 1 2  -> Send/receive (SRM).
    //    Ps = 2 0  -> Normal Linefeed (LNM).
    //CSI ? Pm l
    //  DEC Private Mode Reset (DECRST).
    //    Ps = 1  -> Normal Cursor Keys (DECCKM).
    //    Ps = 2  -> Designate VT52 mode (DECANM).
    //    Ps = 3  -> 80 Column Mode (DECCOLM).
    //    Ps = 4  -> Jump (Fast) Scroll (DECSCLM).
    //    Ps = 5  -> Normal Video (DECSCNM).
    //    Ps = 6  -> Normal Cursor Mode (DECOM).
    //    Ps = 7  -> No Wraparound Mode (DECAWM).
    //    Ps = 8  -> No Auto-repeat Keys (DECARM).
    //    Ps = 9  -> Don't send Mouse X & Y on button press.
    //    Ps = 1 0  -> Hide toolbar (rxvt).
    //    Ps = 1 2  -> Stop Blinking Cursor (att610).
    //    Ps = 1 8  -> Don't print form feed (DECPFF).
    //    Ps = 1 9  -> Limit print to scrolling region (DECPEX).
    //    Ps = 2 5  -> Hide Cursor (DECTCEM).
    //    Ps = 3 0  -> Don't show scrollbar (rxvt).
    //    Ps = 3 5  -> Disable font-shifting functions (rxvt).
    //    Ps = 4 0  -> Disallow 80 -> 132 Mode.
    //    Ps = 4 1  -> No more(1) fix (see curses resource).
    //    Ps = 4 2  -> Disable Nation Replacement Character sets (DEC-
    //    NRCM).
    //    Ps = 4 4  -> Turn Off Margin Bell.
    //    Ps = 4 5  -> No Reverse-wraparound Mode.
    //    Ps = 4 6  -> Stop Logging.  (This is normally disabled by a
    //    compile-time option).
    //    Ps = 4 7  -> Use Normal Screen Buffer.
    //    Ps = 6 6  -> Numeric keypad (DECNKM).
    //    Ps = 6 7  -> Backarrow key sends delete (DECBKM).
    //    Ps = 1 0 0 0  -> Don't send Mouse X & Y on button press and
    //    release.  See the section Mouse Tracking.
    //    Ps = 1 0 0 1  -> Don't use Hilite Mouse Tracking.
    //    Ps = 1 0 0 2  -> Don't use Cell Motion Mouse Tracking.
    //    Ps = 1 0 0 3  -> Don't use All Motion Mouse Tracking.
    //    Ps = 1 0 0 4  -> Don't send FocusIn/FocusOut events.
    //    Ps = 1 0 0 5  -> Disable Extended Mouse Mode.
    //    Ps = 1 0 1 0  -> Don't scroll to bottom on tty output
    //    (rxvt).
    //    Ps = 1 0 1 1  -> Don't scroll to bottom on key press (rxvt).
    //    Ps = 1 0 3 4  -> Don't interpret "meta" key.  (This disables
    //    the eightBitInput resource).
    //    Ps = 1 0 3 5  -> Disable special modifiers for Alt and Num-
    //    Lock keys.  (This disables the numLock resource).
    //    Ps = 1 0 3 6  -> Don't send ESC  when Meta modifies a key.
    //    (This disables the metaSendsEscape resource).
    //    Ps = 1 0 3 7  -> Send VT220 Remove from the editing-keypad
    //    Delete key.
    //    Ps = 1 0 3 9  -> Don't send ESC  when Alt modifies a key.
    //    (This disables the altSendsEscape resource).
    //    Ps = 1 0 4 0  -> Do not keep selection when not highlighted.
    //    (This disables the keepSelection resource).
    //    Ps = 1 0 4 1  -> Use the PRIMARY selection.  (This disables
    //    the selectToClipboard resource).
    //    Ps = 1 0 4 2  -> Disable Urgency window manager hint when
    //    Control-G is received.  (This disables the bellIsUrgent
    //    resource).
    //    Ps = 1 0 4 3  -> Disable raising of the window when Control-
    //    G is received.  (This disables the popOnBell resource).
    //    Ps = 1 0 4 7  -> Use Normal Screen Buffer, clearing screen
    //    first if in the Alternate Screen.  (This may be disabled by
    //    the titeInhibit resource).
    //    Ps = 1 0 4 8  -> Restore cursor as in DECRC.  (This may be
    //    disabled by the titeInhibit resource).
    //    Ps = 1 0 4 9  -> Use Normal Screen Buffer and restore cursor
    //    as in DECRC.  (This may be disabled by the titeInhibit
    //    resource).  This combines the effects of the 1 0 4 7  and 1 0
    //    4 8  modes.  Use this with terminfo-based applications rather
    //    than the 4 7  mode.
    //    Ps = 1 0 5 0  -> Reset terminfo/termcap function-key mode.
    //    Ps = 1 0 5 1  -> Reset Sun function-key mode.
    //    Ps = 1 0 5 2  -> Reset HP function-key mode.
    //    Ps = 1 0 5 3  -> Reset SCO function-key mode.
    //    Ps = 1 0 6 0  -> Reset legacy keyboard emulation (X11R6).
    //    Ps = 1 0 6 1  -> Reset keyboard emulation to Sun/PC style.
    //    Ps = 2 0 0 4  -> Reset bracketed paste mode.
    //
    func cmdResetMode (_ pars: [Int], _ collect: cstring)
    {
        if pars.count == 0 {
            return
        }

        if pars.count > 1 {
            for i in 0..<pars.count {
                resetMode (pars [i], collect)
            }
            return
        }
        resetMode (pars [0], collect)
    }

    func resetMode (_ par: Int, _ collect: cstring)
    {
        if collect == [] {
            switch (par) {
            case 4:
                insertMode = false
            case 20:
                lineFeedMode = false
                break
            default:
                break
            }
        } else if collect == [UInt8 (ascii: "?")] {
            switch (par) {
            case 1:
                applicationCursor = false
            case 3:
                if allow80To132 {
                    // DECCOLM
                    resize (cols: 80, rows: rows)
                    tdel.sizeChanged(source: self)
                    resetToInitialState()
                }
            case 5:
                // Reset default color
                curAttr = CharData.defaultAttr
            case 6:
                // DECOM Reset
                originMode = false
            case 7:
                wraparound = false
            case 12:
                cursorBlink = false
            case 40:
                allow80To132 = false
            case 41:
                // Workaround not implemented 
                break
            case 45:
                reverseWraparound = false
            case 66:
                log ("Switching back to normal keypad.");
                applicationKeypad = false
                syncScrollArea ()
            case 69:
                // DECSLRM
                marginMode = false
            case 9: // X10 Mouse
                mouseMode = .off
            case 1000: // vt200 mouse
                mouseMode = .off
            case 95: // DECNCSM - clear on DECCOLM changes
                // unsupported
                break
            case 1002: // button event mouse
                mouseMode = .off
            case 1003: // any event mouse
                mouseMode = .off
            case 1004: // send focusin/focusout events
                sendFocus = false
            case 1005: // utf8 ext mode mouse
                mouseProtocol = .x10
            case 1006: // sgr ext mode mouse
                mouseProtocol = .x10
            case 1015: // urxvt ext mode mouse
                mouseProtocol = .x10
            case 25: // hide cursor
                hideCursor ()
            case 1048: // alt screen cursor
                cmdRestoreCursor ([], [])
            case 1034:
                // Terminal.app ignores this request, and keeps sending ESC+letter
                break
            case 1049: // alt screen buffer cursor
                fallthrough
            case 47: // normal screen buffer
                fallthrough
            case 1047: // normal screen buffer - clearing it first
                   // Ensure the selection manager has the correct buffer
                buffers!.activateNormalBuffer (clearAlt: par == 1047 || par == 1049)
                if (par == 1049){
                    cmdRestoreCursor ([], [])
                }
                refresh (startRow: 0, endRow: rows - 1)
                syncScrollArea ()
                showCursor ()
                tdel.bufferActivated(source: self)
                
            case 2004: // bracketed paste mode (https://cirw.in/blog/bracketed-paste)
                bracketedPasteMode = false
            case 2026: // synchronized output mode
                synchronizedOutputMode = false
                tdel.synchronizedOutputModeChanged(source: self, enabled: false)
            default:
                log ("Unhandled ? resetMode with \(par) and \(collect)")
                break
            }
        }
    }

    //
    // CSI Pm h  Set Mode (SM).
    //     Ps = 2  -> Keyboard Action Mode (AM).
    //     Ps = 4  -> Insert Mode (IRM).
    //     Ps = 1 2  -> Send/receive (SRM).
    //     Ps = 2 0  -> Automatic Newline (LNM).
    // CSI ? Pm h
    //   DEC Private Mode Set (DECSET).
    //     Ps = 1  -> Application Cursor Keys (DECCKM).
    //     Ps = 2  -> Designate USASCII for character sets G0-G3
    //     (DECANM), and set VT100 mode.
    //     Ps = 3  -> 132 Column Mode (DECCOLM).
    //     Ps = 4  -> Smooth (Slow) Scroll (DECSCLM).
    //     Ps = 5  -> Reverse Video (DECSCNM).
    //     Ps = 6  -> Origin Mode (DECOM).
    //     Ps = 7  -> Wraparound Mode (DECAWM).
    //     Ps = 8  -> Auto-repeat Keys (DECARM).
    //     Ps = 9  -> Send Mouse X & Y on button press.  See the sec-
    //     tion Mouse Tracking.
    //     Ps = 1 0  -> Show toolbar (rxvt).
    //     Ps = 1 2  -> Start Blinking Cursor (att610).
    //     Ps = 1 8  -> Print form feed (DECPFF).
    //     Ps = 1 9  -> Set print extent to full screen (DECPEX).
    //     Ps = 2 5  -> Show Cursor (DECTCEM).
    //     Ps = 3 0  -> Show scrollbar (rxvt).
    //     Ps = 3 5  -> Enable font-shifting functions (rxvt).
    //     Ps = 3 8  -> Enter Tektronix Mode (DECTEK).
    //     Ps = 4 0  -> Allow 80 -> 132 Mode.
    //     Ps = 4 1  -> more(1) fix (see curses resource).
    //     Ps = 4 2  -> Enable Nation Replacement Character sets (DECN-
    //     RCM).
    //     Ps = 4 4  -> Turn On Margin Bell.
    //     Ps = 4 5  -> Reverse-wraparound Mode.
    //     Ps = 4 6  -> Start Logging.  This is normally disabled by a
    //     compile-time option.
    //     Ps = 4 7  -> Use Alternate Screen Buffer.  (This may be dis-
    //     abled by the titeInhibit resource).
    //     Ps = 6 6  -> Application keypad (DECNKM).
    //     Ps = 6 7  -> Backarrow key sends backspace (DECBKM).
    //     Ps = 1 0 0 0  -> Send Mouse X & Y on button press and
    //     release.  See the section Mouse Tracking.
    //     Ps = 1 0 0 1  -> Use Hilite Mouse Tracking.
    //     Ps = 1 0 0 2  -> Use Cell Motion Mouse Tracking.
    //     Ps = 1 0 0 3  -> Use All Motion Mouse Tracking.
    //     Ps = 1 0 0 4  -> Send FocusIn/FocusOut events.
    //     Ps = 1 0 0 5  -> Enable Extended Mouse Mode.
    //     Ps = 1 0 1 0  -> Scroll to bottom on tty output (rxvt).
    //     Ps = 1 0 1 1  -> Scroll to bottom on key press (rxvt).
    //     Ps = 1 0 3 4  -> Interpret "meta" key, sets eighth bit.
    //     (enables the eightBitInput resource).
    //     Ps = 1 0 3 5  -> Enable special modifiers for Alt and Num-
    //     Lock keys.  (This enables the numLock resource).
    //     Ps = 1 0 3 6  -> Send ESC   when Meta modifies a key.  (This
    //     enables the metaSendsEscape resource).
    //     Ps = 1 0 3 7  -> Send DEL from the editing-keypad Delete
    //     key.
    //     Ps = 1 0 3 9  -> Send ESC  when Alt modifies a key.  (This
    //     enables the altSendsEscape resource).
    //     Ps = 1 0 4 0  -> Keep selection even if not highlighted.
    //     (This enables the keepSelection resource).
    //     Ps = 1 0 4 1  -> Use the CLIPBOARD selection.  (This enables
    //     the selectToClipboard resource).
    //     Ps = 1 0 4 2  -> Enable Urgency window manager hint when
    //     Control-G is received.  (This enables the bellIsUrgent
    //     resource).
    //     Ps = 1 0 4 3  -> Enable raising of the window when Control-G
    //     is received.  (enables the popOnBell resource).
    //     Ps = 1 0 4 7  -> Use Alternate Screen Buffer.  (This may be
    //     disabled by the titeInhibit resource).
    //     Ps = 1 0 4 8  -> Save cursor as in DECSC.  (This may be dis-
    //     abled by the titeInhibit resource).
    //     Ps = 1 0 4 9  -> Save cursor as in DECSC and use Alternate
    //     Screen Buffer, clearing it first.  (This may be disabled by
    //     the titeInhibit resource).  This combines the effects of the 1
    //     0 4 7  and 1 0 4 8  modes.  Use this with terminfo-based
    //     applications rather than the 4 7  mode.
    //     Ps = 1 0 5 0  -> Set terminfo/termcap function-key mode.
    //     Ps = 1 0 5 1  -> Set Sun function-key mode.
    //     Ps = 1 0 5 2  -> Set HP function-key mode.
    //     Ps = 1 0 5 3  -> Set SCO function-key mode.
    //     Ps = 1 0 6 0  -> Set legacy keyboard emulation (X11R6).
    //     Ps = 1 0 6 1  -> Set VT220 keyboard emulation.
    //     Ps = 2 0 0 4  -> Set bracketed paste mode.
    // Modes:
    //   http: *vt100.net/docs/vt220-rm/chapter4.html
    //
    func cmdSetMode (_ pars: [Int], _ collect: cstring)
    {
        if pars.count == 0 {
            return
        }

        if pars.count > 1 {
            for i in 0..<pars.count {
                setMode (pars [i], collect)
            }
            return
        }
        setMode (pars [0], collect)
    }

    func setMode (_ par: Int, _ collect: cstring)
    {
        if (collect == []) {
            switch par {
            case 4:
                //Console.WriteLine ("This needs to handle the replace mode as well");
                // https://vt100.net/docs/vt510-rm/IRM.html
                insertMode = true
            case 20:
                // Automatic New Line (LNM)
                lineFeedMode = true
                break;
            default:
                log ("Unhandled verbatim setMode with \(par) and \(collect)")
                break
            }
        } else if collect == [UInt8 (ascii: "?")] {
            switch par {
            case 1:
                applicationCursor = true
            case 2:
                setgCharset (0, charset: CharSets.defaultCharset)
                setgCharset (1, charset: CharSets.defaultCharset)
                setgCharset (2, charset: CharSets.defaultCharset)
                setgCharset (3, charset: CharSets.defaultCharset)
                // set VT100 mode here
                
            case 3: // DECCOLM - go to 132 col mode
                if allow80To132 {
                    resize (cols: 132, rows: rows)
                    resetToInitialState()
                    tdel.sizeChanged(source: self)
                }
            case 5:
                // Inverted colors
                curAttr = CharData.invertedAttr
            case 6:
                // DECOM Set
                originMode = true
            case 7:
                wraparound = true
            case 12:
                cursorBlink = true
                break;
            case 40:
                allow80To132 = true
            case 66:
                log ("Serial port requested application keypad.")
                applicationKeypad = true
                syncScrollArea ()
            case 9:
                // X10 Mouse
                mouseMode = .x10
            case 45: // Xterm Reverse Wrap-around
                // reverse wraparound can only be enabled if Auto-wrap is enabled (DECAWM)
                if wraparound {
                    reverseWraparound = true
                }
            case 69:
                // Enable left and right margin mode (DECLRMM),
                marginMode = true
            case 95: // DECNCSM - clear on DECCOLM changes
                // unsupported
                break
            case 1000:
                // SET_VT200_HIGHLIGHT_MOUSE
                mouseMode = .vt200
            case 1002:
                // SET_BTN_EVENT_MOUSE
                mouseMode = .buttonEventTracking

            case 1003:
                // SET_ANY_EVENT_MOUSE
                mouseMode = .anyEvent

            case 1004: // send focusin/focusout events
                   // focusin: ^[[I
                   // focusout: ^[[O
                sendFocus = true
            case 1005:
                // utf8 ext mode mouse
                mouseProtocol = .utf8
                break;
            case 1006: // sgr ext mode mouse
                mouseProtocol = .sgr
            case 1015: // urxvt ext mode mouse
                mouseProtocol = .urxvt
            case 25: // show cursor
                showCursor()
            case 63:
                // DECRLM - Cursor Right to Left Mode, not supported
                break
            case 1034:
                // Terminal.app ignores this request, and keeps sending ESC+letter
                // Given our UTF8 world, I do not think this is a worth encoding
                break
            case 1048: // alt screen cursor
                cmdSaveCursor ([], [])
            case 1049: // alt screen buffer cursor
                cmdSaveCursor ([], [])
                // FALL-THROUGH
                fallthrough
            case 47: // alt screen buffer
                fallthrough
            case 1047: // alt screen buffer
                // the alternate screen starts with default keyboard flags; an
                // application that pushed kitty keyboard flags in a previous
                // alt-screen session and died without popping must not haunt
                // the next full-screen application
                kittyKeyboardStackAlt = [0]
                buffers!.activateAltBuffer (fillAttr: nil)
                refresh (startRow: 0, endRow: rows - 1)
                syncScrollArea ()
                showCursor ()
                tdel.bufferActivated(source: self)
                
            case 2004: // bracketed paste mode (https://cirw.in/blog/bracketed-paste)
                // TODO: must implement bracketed paste mode
                bracketedPasteMode = true
            case 2026: // synchronized output mode
                synchronizedOutputMode = true
                tdel.synchronizedOutputModeChanged(source: self, enabled: true)
            default:
                log ("Unhandled ? setMode with \(par) and \(collect)")
                break;
            }
        } else {
            log ("Unhandled setMode with \(par) and \(collect)")
        }
        
    }


    //
    // CSI Ps g  Tab Clear (TBC).
    //     Ps = 0  -> Clear Current Column (default).
    //     Ps = 3  -> Clear All.
    // Potentially:
    //   Ps = 2  -> Clear Stops on Line.
    //   http://vt100.net/annarbor/aaa-ug/section6.html
    //
    func cmdTabClear (_ pars: [Int], _ collect: cstring)
    {
        let p = pars.count == 0 ? 0 : pars [0]
        if p == 0 {
            buffer.tabClear(pos: buffer.x)
        } else if (p == 3) {
            buffer.clearTabStops ()
        }
    }


    //
    // CSI Ps ; Ps f
    //   Horizontal and Vertical Position [row;column] (default =
    //   [1,1]) (HVP).
    //
    func cmdHVPosition (_ pars: [Int], _ collect: cstring)
    {
        var p = 1
        var q = 1
        if pars.count > 0 {
            p = max (pars [0], 1)
            if (pars.count > 1){
                q = max (pars [1], 1)
            }
        }
        
        buffer.y = p - 1 + (originMode ? buffer.scrollTop : 0)
        if buffer.y >= rows {
            buffer.y = rows - 1
        }
        
        buffer.x = q - 1 + (originMode && marginMode ? buffer.marginLeft : 0)
        if buffer.x >= cols {
            buffer.x = cols - 1
        }
    }

    //
    // CSI Pm e  Vertical Position Relative (VPR)
    //   [rows] (default = [row+1,column])
    // reuse CSI Ps B ?
    //
    func cmdVPositionRelative (_ pars: [Int], _ collect: cstring)
    {
        let p = max (pars.count == 0 ? 1 : pars [0], 1)
        let newY = buffer.y + p

        if newY >= rows {
            buffer.y = rows - 1
        } else {
            buffer.y = newY
        }

        // If the end of the line is hit, prevent this action from wrapping around to the next line.
        if buffer.x >= cols {
            buffer.x -= 1
        }
    }


    //
    // CSI Pm d  Vertical Position Absolute (VPA)
    //   [row] (default = [1,column])
    //
    func cmdLinePosAbsolute (_ pars: [Int], collect: cstring)
    {
        let p = max (pars.count == 0 ? 1 : pars [0], 1)

        if (p - 1 >= rows) {
            buffer.y = rows - 1
        } else {
            buffer.y = p - 1
        }
    }

    //
    // CSI Ps c  Send Device Attributes (Primary DA).
    //     Ps = 0  or omitted -> request attributes from terminal.  The
    //     response depends on the decTerminalID resource setting.
    //     -> CSI ? 1 ; 2 c  (``VT100 with Advanced Video Option'')
    //     -> CSI ? 1 ; 0 c  (``VT101 with No Options'')
    //     -> CSI ? 6 c  (``VT102'')
    //     -> CSI ? 6 0 ; 1 ; 2 ; 6 ; 8 ; 9 ; 1 5 ; c  (``VT220'')
    //   The VT100-style response parameters do not mean anything by
    //   themselves.  VT220 parameters do, telling the host what fea-
    //   tures the terminal supports:
    //     Ps = 1  -> 132-columns.
    //     Ps = 2  -> Printer.
    //     Ps = 6  -> Selective erase.
    //     Ps = 8  -> User-defined keys.
    //     Ps = 9  -> National replacement character sets.
    //     Ps = 1 5  -> Technical characters.
    //     Ps = 2 2  -> ANSI color, e.g., VT525.
    //     Ps = 2 9  -> ANSI text locator (i.e., DEC Locator mode).
    // CSI > Ps c
    //   Send Device Attributes (Secondary DA).
    //     Ps = 0  or omitted -> request the terminal's identification
    //     code.  The response depends on the decTerminalID resource set-
    //     ting.  It should apply only to VT220 and up, but xterm extends
    //     this to VT100.
    //     -> CSI  > Pp ; Pv ; Pc c
    //   where Pp denotes the terminal type
    //     Pp = 0  -> ``VT100''.
    //     Pp = 1  -> ``VT220''.
    //   and Pv is the firmware version (for xterm, this was originally
    //   the XFree86 patch number, starting with 95).  In a DEC termi-
    //   nal, Pc indicates the ROM cartridge registration number and is
    //   always zero.
    // More information:
    //   xterm/charproc.c - line 2012, for more information.
    //   vim responds with ^[[?0c or ^[[?1c after the terminal's response (?)
    //
    func cmdSendDeviceAttributes (_ pars: [Int], collect: cstring) {        
        if pars.count > 0 && pars [0] > 0 {
#if DEBUG
            // make sure collect is valid null-terminated c string before
            // logging it
            if let last = collect.last, last == 0 {
                log ("cmdSendDeviceAttributes got \(pars) and \(String(cString: collect))")
            }
#endif
            return
        }

        if collect == [UInt8 (ascii: ">")] || collect == [UInt8 (ascii: ">"), UInt8 (ascii: "0")] {
            // DA2 Secondary Device Attributes
            if pars.count == 0 || pars [0] == 0 {
                let vt510 = 61 // we identified as a vt510
                let kbd = 1 // PC-style keyboard
                sendResponse(cc.CSI, ">\(vt510);20;\(kbd)c")
                return
            }
            log ("Got a CSI > c with an unknown set of argument")
            return
        }
        let name = options.termName
        if collect == [] {
            if name.hasPrefix("xterm") || name.hasPrefix ("rxvt-unicode") || name.hasPrefix("screen") {
                sendResponse (cc.CSI, "?1;2c")
            } else if name.hasPrefix ("linux") {
                sendResponse (cc.CSI, "?6c")
            }
        } else if collect.count == 1 && collect [0] == UInt8 (ascii: ">") {
            // xterm and urxvt
            // seem to spit this
            // out around ~370 times (?).
            if name.hasPrefix ("xterm") {
                sendResponse (cc.CSI, ">0;276;0c")
            } else if name.hasPrefix ("rxvt-unicode") {
                sendResponse (cc.CSI, ">85;95;0c")
            } else if name.hasPrefix ("linux") {
                // not supported by linux console.
                // linux console echoes parameters.
                sendResponse ("\(pars[0])c")
            } else if name.hasPrefix ("screen") {
                sendResponse (cc.CSI, ">83;40003;0c")
            }
        }
    }


    //
    // CSI Ps b  Repeat the preceding graphic character Ps times (REP).
    //
    func cmdRepeatPrecedingCharacter (_ pars: [Int], collect: cstring)
    {
        // more repeats than cells on the screen only scroll the same character past
        let p = min (cols * rows, max (pars.count == 0 ? 1 : pars [0], 1))
        let line = buffer.lines [buffer.yBase + buffer.y]
        let chData = buffer.x - 1 < 0 ? CharData (attribute: CharData.defaultAttr) : line [buffer.x - 1]
        
        for _ in 0..<p {
            insertCharacter(chData)
        }
    }

    //
    //CSI Pm a  Character Position Relative
    //  [columns] (default = [row,col+1]) (HPR)
    //reuse CSI Ps C ?
    //
    func cmdHPositionRelative (_ pars: [Int], collect: cstring)
    {
        let p = max (pars.count == 0 ? 1 : pars [0], 1)
        
        buffer.x += p
        if buffer.x >= cols {
            buffer.x = cols - 1
        }
    }

    //
    // CSI Pm `  Character Position Absolute
    //   [column] (default = [row,1]) (HPA).
    //
    func cmdCharPosAbsolute (_ pars: [Int], collect: cstring)
    {
        let p = max (pars.count == 0 ? 1 : pars [0], 1)

        buffer.x = p - 1
        if buffer.x >= cols {
            buffer.x = cols - 1
        }
    }

    //
    //CSI Ps Z  Cursor Backward Tabulation Ps tab stops (default = 1) (CBT).
    //
    func cmdCursorBackwardTab (_ pars: [Int], collect: cstring)
    {
        if buffer.x > cols {
            return
        }
        let p = min (cols, max (pars.count == 0 ? 1 : pars [0], 1))

        for _ in 0..<p {
            buffer.x = buffer.previousTabStop ()
        }
    }

    //
    // CSI Ps X
    // Erase Ps Character(s) (default = 1) (ECH).
    //
    func cmdEraseChars (_ pars: [Int], collect: cstring)
    {
        let p = max (pars.count == 0 ? 1 : pars [0], 1)

        buffer.lines [buffer.y + buffer.yBase].replaceCells (
            start: buffer.x,
            end: buffer.x + p,
            fillData: CharData (attribute:  eraseAttr ()))
    }

    func csiT (_ pars: [Int], collect: cstring)
    {
        if collect.count == 0 {
            cmdScrollDown(pars)
        } else if collect == [UInt8 (ascii: ">")] {
            cmdXtermTitleModeReset(pars)
        }
    }
    //
    // CSI Ps T  Scroll down Ps lines (default = 1) (SD).
    //
    func cmdScrollDown (_ pars: [Int])
    {
        let p = min (max (pars.count == 0 ? 1 : pars [0], 1), rows)
        let da = CharData.defaultAttr

        let row = buffer.scrollTop + buffer.yBase

        let columnCount = buffer.marginRight-buffer.marginLeft+1
        let rowCount = buffer.scrollBottom-buffer.scrollTop
        for _ in 0..<p {
            for i in (0..<rowCount).reversed() {
                let src = buffer.lines [row+i]
                let dst = buffer.lines [row+i+1]
                
                dst.copyFrom(src, srcCol: buffer.marginLeft, dstCol: buffer.marginLeft, len: columnCount)
            }
            let last = buffer.lines [row]
            last.fill (with: CharData (attribute: da), atCol: buffer.marginLeft, len: columnCount)
        }
        if hasKittyPlacements {
            // the text moved within the margins whether or not margin mode is on
            scrollKittyPlacementsInMargins (top: row, bottom: buffer.scrollBottom + buffer.yBase,
                                            left: buffer.marginLeft, right: buffer.marginRight, delta: p)
        }
        // this.maxRange();
        updateRange (buffer.scrollTop)
        updateRange (buffer.scrollBottom)
        informLineChangeInterval(buffer.scrollTop, buffer.scrollBottom)
    }

    //
    // CSI Ps S  Scroll up Ps lines (default = 1) (SU).
    //
    func cmdScrollUp (_ pars: [Int], collect: cstring)
    {
        let p = min (max (pars.count == 0 ? 1 : pars [0], 1), rows)
        let da = CharData.defaultAttr

        if marginMode {
            let row = buffer.scrollTop + buffer.yBase

            let columnCount = buffer.marginRight-buffer.marginLeft+1
            let rowCount = buffer.scrollBottom-buffer.scrollTop
            for _ in 0..<p {
                for i in 0..<(rowCount) {
                    let src = buffer.lines [row+i+1]
                    let dst = buffer.lines [row+i]
                    
                    dst.copyFrom(src, srcCol: buffer.marginLeft, dstCol: buffer.marginLeft, len: columnCount)
                }
                let last = buffer.lines [row+rowCount]
                last.fill (with: CharData (attribute: da), atCol: buffer.marginLeft, len: columnCount)
            }
        } else {
            for _ in 0..<p {
                buffer.lines.splice (start: buffer.yBase + buffer.scrollTop, deleteCount: 1,
                                     items: [], change: updateLine)
                buffer.lines.splice (start: buffer.yBase + buffer.scrollBottom, deleteCount: 0,
                                     items: [buffer.getBlankLine (attribute: da)],
                                     change: updateLine)
            }
        }
        if hasKittyPlacements {
            scrollKittyPlacementsInMargins (top: buffer.yBase + buffer.scrollTop, bottom: buffer.yBase + buffer.scrollBottom,
                                            left: marginMode ? buffer.marginLeft : 0,
                                            right: marginMode ? buffer.marginRight : cols - 1,
                                            delta: -p)
        }
        // this.maxRange();
        updateRange (buffer.scrollTop)
        updateRange (buffer.scrollBottom)
        informLineChangeInterval(buffer.scrollTop, buffer.scrollBottom)
    }

    //
    // CSI Ps P
    // Delete Ps Character(s) (default = 1) (DCH).
    //
    func cmdDeleteChars (pars: [Int], _ collect: cstring)
    {
        let buffer = self.buffer
        var p = max (pars.count == 0 ? 1 : pars [0], 1)
        
        if marginMode {
            if buffer.x < buffer.marginLeft || buffer.x > buffer.marginRight {
                return
            }
            if buffer.x + p > buffer.marginRight {
                p = buffer.marginRight - buffer.x + 1
            }
        }
        // buffer.x = buffer.cols is a special case on the edge, we do not delete columns in that boundary
        if buffer.x == buffer.cols {
            return
        }
        buffer.lines [buffer.y + buffer.yBase].deleteCells (
            pos: buffer.x, n: p, rightMargin: marginMode ? buffer.marginRight : cols-1, fillData: CharData (attribute: eraseAttr ()))
        
        updateRange (buffer.y)
    }

    //
    // CSI Ps M
    // Delete Ps Line(s) (default = 1) (DL).
    //
    func cmdDeleteLines (_ pars: [Int], _ collect: cstring)
    {
        restrictCursor()
        let buffer = self.buffer
        // No point deleting more lines than the available rows, prevents
        // a denial of service caused by very large numbers passed here
        let p = min (buffer.rows+1, max (pars.count == 0 ? 1 : pars [0], 1))
        let row = buffer.y + buffer.yBase
        var j = rows - 1 - buffer.scrollBottom
        j = rows - 1 + buffer.yBase - j
        let ea = eraseAttr ()
        
        if marginMode {
            if buffer.x >= buffer.marginLeft && buffer.x <= buffer.marginRight {
                let columnCount = buffer.marginRight-buffer.marginLeft+1
                let rowCount = buffer.scrollBottom-buffer.scrollTop
                for _ in 0..<p {
                    for i in 0..<(rowCount) {
                        let src = buffer.lines [row+i+1]
                        let dst = buffer.lines [row+i]
                        
                        dst.copyFrom(src, srcCol: buffer.marginLeft, dstCol: buffer.marginLeft, len: columnCount)
                    }
                    
                    let last = buffer.lines [row+rowCount]
                    last.fill (with: CharData (attribute: ea), atCol: buffer.marginLeft, len: columnCount)
                }
            }
        } else {
            if buffer.y >= buffer.scrollTop && buffer.y <= buffer.scrollBottom {
                for _ in 0..<p {
                    // test: echo -e '\e[44m\e[1M\e[0m'
                    // blankLine(true) - xterm/linux behavior
                    buffer.lines.splice (start: row, deleteCount: 1, items: [], change: updateLine)
                    buffer.lines.splice (start: j, deleteCount: 0,
                                         items: [buffer.getBlankLine (attribute: ea)],
                                         change: updateLine)
                }
            }
        }
        
        // this.maxRange();
        updateRange (buffer.y)
        updateRange (buffer.scrollBottom)
        informLineChangeInterval(buffer.y, buffer.scrollBottom)
    }

    //
    // CSI Ps ' ~
    // Delete Ps Column(s) (default = 1) (DECDC), VT420 and up.
    //
    // @vt: #Y CSI DECDC "Delete Columns"  "CSI Ps ' ~"  "Delete `Ps` columns at cursor position."
    // DECDC deletes `Ps` times columns at the cursor position for all lines with the scroll margins,
    // moving content to the left. Blank columns are added at the right margin.
    // DECDC has no effect outside the scrolling margins.

    func cmdDeleteColumns (_ pars: [Int], _ collect: cstring)
    {
        let buffer = self.buffer
        if buffer.y > buffer.scrollBottom || buffer.y < buffer.scrollTop {
            return
        }
        // buffer.x = buffer.cols is a special case on the edge, we do not delete columns in that boundary
        if buffer.x == buffer.cols {
            return
        }
        if marginMode {
            if buffer.x < buffer.marginLeft || buffer.x > buffer.marginRight {
                return
            }
        }

        let p = max (pars.count == 0 ? 1 : pars [0], 1)
        
        for y in buffer.scrollTop...buffer.scrollBottom {
            let line = buffer.lines [buffer.yBase + y]
            line.deleteCells(pos: buffer.x, n: p, rightMargin: marginMode ? buffer.marginRight : cols-1, fillData: buffer.getNullCell(attribute: eraseAttr()))
            line.isWrapped = false
        }
        updateRange (buffer.scrollTop)
        updateRange (buffer.scrollBottom)
        informLineChangeInterval(buffer.scrollTop, buffer.scrollBottom)
    }


    //
    // Helper method to reset cells in a terminal row.
    // The cell gets replaced with the eraseChar of the terminal and the isWrapped property is set to false.
    // @param y row index
    //
    func resetBufferLine (y: Int)
    {
        eraseInBufferLine (y: y, start: 0, end: cols, clearWrap: true)
        tdel.lineChange(source: self, y: y)
    }

    /**
     * Reports that the terminal gained or lost focus, as CSI I or CSI O, when the
     * application asked for focus events (DECSET 1004). Nothing is sent otherwise.
     */
    public func sendFocusChange (focused: Bool)
    {
        guard sendFocus else { return }
        sendResponse (cc.CSI, focused ? "I" : "O")
    }

    /**
     * Sends the provided text to the connected backend
     */
    public func sendResponse (text: String)
    {
        tdel.send (source: self, data: ([UInt8] (text.utf8))[...])
    }
    
    /**
     * Sends the provided text to the connected backend, takes a variable list of arguments
     * that could be either [UInt8], Strings, or a single UInt8 value.
     */
    public func sendResponse (_ items: Any ...)
    {
        var buffer: [UInt8] = []
        
        for item in items {
            if let arr = item as? [UInt8] {
                buffer.append(contentsOf: arr)
            } else if let str = item as? String {
                buffer.append (contentsOf: [UInt8] (str.utf8))
            } else if let c = item as? UInt8 {
                buffer.append (c)
            } else {
                log ("Do not know how to handle type \(item)")
            }
        }
        tdel.send (source: self, data: buffer[...])
    }
    
#if DEBUG
    public var silentLog = false
#else
    public var silentLog = true
#endif
    
    func error (_ text: String)
    {
        if !silentLog {
            print("Error: \(text)")
        }
    }
    
    func log (_ text: String)
    {
        if !silentLog {
            print("Info: \(text)")
        }
    }
    
    /**
     * Processes the provided byte-array coming from the backend
     */
    public func feed (byteArray: [UInt8])
    {
        parse (buffer: byteArray[...])
    }
    
    public func feed (text: String)
    {
        parse (buffer: ([UInt8] (text.utf8))[...])
    }

    public func feed (buffer: ArraySlice<UInt8>)
    {
        parse (buffer: buffer)
    }

    public func parse (buffer: ArraySlice<UInt8>)
    {
        parser.parse(data: buffer)
    }
 
    /**
     * Registers the given line as requiring to be updated by the front-end engine
     *
     * The front-end engine should call `getUpdateRange` to
     * determine which region in the screen needs to be redrawn.   This method adds the specified
     * line to the range of modified lines
     *
     * Scrolling tells if this was just issued as part of scrolling which we don't register for the
     * scroll-invariant update ranges.
     */
    func updateRange (_ y: Int, scrolling: Bool = false)
    {        
        if !scrolling {
            tdel.lineChange(source: self, y: y)
            
            let effectiveY = buffer.yDisp + y
            if effectiveY >= 0 {
#if xxx_DEBUG
            NSLog("updateRange: effectiveY=\(effectiveY), yDisp=\(buffer.yDisp)")
#endif
                
                if effectiveY < scrollInvariantRefreshStart {
                    scrollInvariantRefreshStart = effectiveY
                }
                if effectiveY > scrollInvariantRefreshEnd {
                    scrollInvariantRefreshEnd = effectiveY
                }
            }
        }
        
        if y >= 0 {
            if y < refreshStart {
                refreshStart = y
            }
            if y > refreshEnd {
                refreshEnd = y
            }
        }
    }
    
    private func updateLine(_ y: Int) {
        tdel.lineChange(source: self, y: y - buffer.yBase)
    }
    
    private func informLineChangeInterval(_ y1: Int, _ y2: Int) {
        // the cursor row can lie below the scroll region, which is an empty interval
        if y1 > y2 {
            return
        }
        for y in y1...y2 {
            tdel.lineChange(source: self, y: y)
        }
    }
    
    public func updateFullScreen ()
    {
        refreshStart = 0
        refreshEnd = rows
        
        scrollInvariantRefreshStart = buffer.yDisp
        scrollInvariantRefreshEnd = buffer.yDisp + rows
    }
    
    /**
     * Returns the starting and ending lines that need to be redrawn, or nil
     * if no part of the screen needs to be updated.
     */
    public func getUpdateRange () -> (startY: Int, endY: Int)?
    {
        if refreshEnd == -1 && refreshStart == Int.max {
            //print ("Emtpy update range")
            return nil
        }
        //print ("Update: \(refreshStart) \(refreshEnd)")
        return (refreshStart, refreshEnd)
    }
    
    /** Check for payload identifiers that are not in use and stop retaining their payload,
        to avoid accumulting memory for images and URLs that are no longer visible or
            available by scrolling.  */
    public func garbageCollectPayload() {
        // skip the buffer scan entirely when nothing has been allocated since the last sweep
        if !atoms.hasCollectableAtoms {
            return
        }

        // check all atoms used in both buffers
        var used = Set<UInt16>()
        for buffer in [buffers.normal, buffers.alt] {
            for line in buffer._lines.array {
                if let array = line?.data {
                    for data in array {
                        let code = data.payload.code
                        if code > 0 {
                            used.insert(code)
                        }
                    }
                }
            }
        }

        atoms.garbageCollect (used: used)
    }
    
    /**
     * Returns the starting and ending lines that need to be redrawn, or nil
     * if no part of the screen needs to be updated.
     *
     * This is different from getUpdateRange() in that lines are from start of scroll back,
     * not what the terminal has visible right now.
     */
    public func getScrollInvariantUpdateRange () -> (startY: Int, endY: Int)?
    {
        if scrollInvariantRefreshEnd == -1 && scrollInvariantRefreshStart == Int.max {
            //print ("Emtpy update range")
            return nil
        }
        //print ("Update: \(scrollInvariantRefreshStart) \(scrollInvariantRefreshEnd)")
        return (scrollInvariantRefreshStart, scrollInvariantRefreshEnd)
    }
    
    /**
     * Clears the state of the pending display redraw region.
     */
    public func clearUpdateRange ()
    {
        refreshStart = Int.max
        refreshEnd = -1
        
        scrollInvariantRefreshStart = Int.max
        scrollInvariantRefreshEnd = -1
    }
    
    /**
     * Zero-based (row, column) of cursor location relative to visible part of display.
     */
    public func getCursorLocation() -> (Int, Int) {
        return (buffer.x, buffer.y)
    }
    
    /**
     * Uppermost visible row.
     */
    public func getTopVisibleRow() -> Int {
        return buffer.yDisp
    }
    
    // ESC c Full Reset (RIS)
    /// This performs a full reset of the terminal, like a soft reset, but additionally resets the buffer conents and scroll area.
    /// for a soft reset see `softReset`
    /// keepProgramStatus is for a host that resets the terminal itself, such as when tmux
    /// control mode starts, where the records are not the program's to lose
    public func resetToInitialState (keepProgramStatus: Bool = false)
    {
#if DEBUG
        print("tmux: resetToInitialState called yBase=\(buffer.yBase) lines=\(buffer.lines.count)")
#endif
        feedStats.appTransition = true
        options.rows = rows
        options.cols = cols
        let savedCursorHidden = cursorHidden
        // RIS removes all program status records, while a soft reset keeps them
        if !keepProgramStatus {
            clearProgramStatus ()
        }
        setup (isReset: true)
        // kitty images and placements on both screens go with the reset, as does a
        // transmission still arriving, which would otherwise continue into the next stream
        abandonKittyGraphicsTransmission ()
        clearAllKittyImages ()
        // the normal buffer was replaced and the alternate one is cleared before it
        // shows again, so no visible cell refers to an underline colour any more
        underlineColors.reset ()
        cursorHidden = savedCursorHidden
        refresh (startRow: 0, endRow: rows-1)
        syncScrollArea ()
#if DEBUG
        print("tmux: resetToInitialState done yBase=\(buffer.yBase) lines=\(buffer.lines.count)")
#endif
    }

    // extracts state string from SFSTATE:...:SFSTATE envelope and restores
    func processSFSTATE(_ bytes: ArraySlice<UInt8>) {
        let payload = bytes.dropFirst(8) // strip "SFSTATE:" prefix
        let trimmed = payload.prefix(while: { $0 != 10 && $0 != 13 })
        let isCapture = tmuxCaptureExpected
        if let state = String(data: Data(trimmed), encoding: .utf8) {
            restoreTmuxState(from: state, fullRestore: isCapture)
        }
        // only arm capture phases when capture-pane commands were actually
        // sent alongside this SFSTATE query; standalone state queries (e.g.
        // from onTmuxPaneOutput) must not suppress %output
        if tmuxCaptureExpected {
            tmuxCaptureExpected = false
            // switch to normal buffer so capture phases 3 (scrollback) and 2
            // (saved normal) render into the normal buffer; phase 1 will
            // activate alt buffer if needed
            if buffers!.isAlternateBuffer {
                buffers!.activateNormalBuffer(clearAlt: false)
            }
            // reset the buffer so stale scrollback from a previous session
            // doesn't leak into the new capture (e.g. yBase=1253 from an
            // old session with massive history)
            buffer.clear()
            buffer.yBase = 0
            buffer.fillViewportRows()
            // %output stops until the captures are in, so a kitty transmission or apc
            // in progress cannot complete, and the placements anchored to the cleared
            // lines would float over the replayed text; virtual placements and image
            // data stay for the placeholders the replay brings back
            abandonKittyGraphicsTransmission ()
            clearKittyPlacementsForCaptureReplay ()
            tmuxCaptureRemaining = 3
            tmuxCaptureNeedsClear = true
#if DEBUG
            print("tmux: SFSTATE armed captureRemaining=3")
#endif
        } else {
#if DEBUG
            print("tmux: SFSTATE standalone (no capture armed)")
#endif
        }
    }

    /// Restores terminal state from tmux pane flags (queried via display-message).
    /// The input is tab-separated key=value pairs matching tmux format variables.
    /// When fullRestore is false (standalone query), input-encoding modes like
    /// keypad are skipped since %output already tracks them in real-time and
    /// standalone queries can catch transient states during resize.
    public func restoreTmuxState(from state: String, fullRestore: Bool = true) {
#if DEBUG
        print("tmux: pre-restore cursor=(\(buffer.x),\(buffer.y)) scrollRegion=\(buffer.scrollTop)-\(buffer.scrollBottom) rows=\(rows) alt=\(buffers!.isAlternateBuffer)")
#endif
        var dict = [String: String]()
        for pair in state.split(separator: "\t") {
            let kv = pair.split(separator: "=", maxSplits: 1)
            if kv.count == 2 {
                dict[String(kv[0])] = String(kv[1])
            }
        }

        func flag(_ key: String) -> Bool { dict[key] == "1" }
        func int(_ key: String) -> Int? { dict[key].flatMap { Int($0) } }

        // current pane id, used for -A '<pane>:continue' commands and to
        // route %output to the visible pane
        if let pid = dict["pane_id"], !pid.isEmpty {
            currentTmuxPaneId = pid
        }
        // session and window ids, used to ignore notifications about other
        // sessions and windows on the same server
        if let sid = dict["session_id"], !sid.isEmpty {
            currentTmuxSessionId = sid
        }
        if let wid = dict["window_id"], !wid.isEmpty {
            currentTmuxWindowId = wid
        }

        // mouse mode (priority matches iTerm2/tmux tty.c)
        if flag("mouse_all_flag") {
            mouseMode = .anyEvent
        } else if flag("mouse_button_flag") {
            mouseMode = .buttonEventTracking
        } else if flag("mouse_standard_flag") {
            mouseMode = .vt200
        } else {
            mouseMode = .off
        }

        // mouse protocol encoding (SGR takes priority over UTF-8)
        if flag("mouse_sgr_flag") {
            mouseProtocol = .sgr
        } else if flag("mouse_utf8_flag") {
            mouseProtocol = .utf8
        } else {
            mouseProtocol = .x10
        }

        // cursor visibility
        if let v = dict["cursor_flag"] { cursorHidden = v == "0" }

        // insert mode
        if let v = dict["insert_flag"] { insertMode = v == "1" }

        // input-encoding modes: only restore during full (capture-based) restores
        // since %output already tracks these in real-time and standalone queries
        // can catch transient states (e.g. mc sends DECKPAM during resize)
        if fullRestore {
            // application cursor keys (DECCKM)
            if let v = dict["keypad_cursor_flag"] { applicationCursor = v == "1" }

            // application keypad
            if let v = dict["keypad_flag"] { applicationKeypad = v == "1" }
        }

        // wraparound mode
        if let v = dict["wrap_flag"] { wraparound = v == "1" }

        // origin mode (DECOM)
        if let v = dict["origin_flag"] { originMode = v == "1" }

        // scroll region. These arrive verbatim from a tmux state query, so hold
        // them to the same rule DECSTBM enforces: on screen and at least two
        // lines tall. A degenerate region reaches shiftElements as count <= 0.
        if let top = int("scroll_region_upper"), let bottom = int("scroll_region_lower") {
            let clampedTop = max(0, min(top, rows - 1))
            let clampedBottom = max(0, min(bottom, rows - 1))
            if clampedTop < clampedBottom {
                buffer.scrollTop = clampedTop
                buffer.scrollBottom = clampedBottom
            }
        }

        // alternate screen
        let altOn = flag("alternate_on")
        let isAlt = buffers!.isAlternateBuffer
        // store for capture handler phases
        tmuxStateAlternateOn = altOn
        tmuxStateHistorySize = int("history_size") ?? 0
        if altOn && !isAlt {
            if tmuxCaptureRemaining > 0 {
                // defer alt switch — capture handler phase 1 will activate alt
                // after rendering scrollback + saved normal into the normal buffer
            } else {
                buffers!.activateAltBuffer(fillAttr: nil)
                tdel.bufferActivated(source: self)
            }
        } else if !altOn && isAlt {
            buffers!.activateNormalBuffer(clearAlt: false)
            tdel.bufferActivated(source: self)
        }

        // saved cursor for alternate screen
        // tmux returns 4294967295 (UINT_MAX) when no saved cursor exists
        if let sx = int("alternate_saved_x"), let sy = int("alternate_saved_y"),
           sx >= 0, sx < cols, sy >= 0, sy < rows {
            // when alternate is active, these are the normal-screen saved cursor
            // when normal is active, these are the alternate-screen saved cursor
            let otherBuffer = altOn ? buffers!.normal : buffers!.alt
            otherBuffer.savedX = sx
            otherBuffer.savedY = sy
        }

        // tab stops
        if let tabs = dict["pane_tabs"], !tabs.isEmpty {
            let tabCols = tabs.split(separator: ",").compactMap { Int($0) }
            if !tabCols.isEmpty {
                // clear all and set from tmux data
                for i in 0..<buffer.tabStops.count {
                    buffer.tabStops[i] = false
                }
                for col in tabCols where col >= 0 && col < buffer.tabStops.count {
                    buffer.tabStops[col] = true
                }
            }
        }

        // cursor style and blink (skip if tmux doesn't have these variables)
        let blinking = flag("cursor_blinking")
        if let shape = dict["cursor_shape"], !shape.isEmpty {
            let style: CursorStyle
            switch shape {
            case "underline":
                style = blinking ? .blinkUnderline : .steadyUnderline
            case "bar":
                style = blinking ? .blinkingBar : .steadyBar
            default: // "block" or "default"
                style = blinking ? .blinkBlock : .steadyBlock
            }
            setCursorStyle(style)
            cursorBlink = blinking
        }

        // bracketed paste mode (tmux 3.x+)
        if dict["bracket_paste_flag"] != nil {
            bracketedPasteMode = flag("bracket_paste_flag")
        }

        // restore cursor from state data; if captures follow,
        // tmuxCaptureRemaining will guide phase-based rendering
        if let cx = int("cursor_x"), let cy = int("cursor_y") {
            buffer.x = max(0, min(cx, cols - 1))
            buffer.y = max(0, min(cy, rows - 1))
        }

#if DEBUG
        print("tmux: restored state: mouse=\(mouseMode)/\(mouseProtocol) alt=\(altOn) hsize=\(tmuxStateHistorySize) origin=\(originMode) scroll=\(buffer.scrollTop)-\(buffer.scrollBottom) insert=\(insertMode) appCursor=\(applicationCursor) wrap=\(wraparound) bracketedPaste=\(bracketedPasteMode) cursorStyle=\(options.cursorStyle) cursorBlink=\(cursorBlink) captureRemaining=\(tmuxCaptureRemaining)")
#endif
    }

    // Support for:
    // ESC 6 Back Index (DECBI) and
    // ESC 9 Forward Index (DECFI)
    func columnIndex (back: Bool)
    {
        let buffer = self.buffer
        let x = buffer.x
        let leftMargin = buffer.marginLeft
        if back {
            if x == leftMargin {
                columnScroll (back: back, at: x)
            } else {
                cursorBackward(count: 1)
            }
        } else {
            let rightMargin = buffer.marginRight
            if x == rightMargin  {
                columnScroll (back: back, at: leftMargin)
            } else if x == buffer.cols {
                // on the boundaries, we ignore, test_DECFI_WholeScreenScrolls
            } else {
                cursorForward(count: 1)
            }
        }
    }
    
    func columnScroll (back: Bool, at: Int)
    {
        if buffer.y < buffer.scrollTop || buffer.y > buffer.scrollBottom || buffer.x < buffer.marginLeft || buffer.x > buffer.marginRight {
            return
        }
        for y in buffer.scrollTop...buffer.scrollBottom {
            let line = buffer.lines [buffer.yBase + y]
            if back {
                line.insertCells(pos: at, n: 1, rightMargin: marginMode ? buffer.marginRight : cols-1, fillData: buffer.getNullCell())
            } else {
                line.deleteCells(pos: at, n: 1, rightMargin: marginMode ? buffer.marginRight : cols-1, fillData: buffer.getNullCell(attribute: eraseAttr()))
            }
            //line.isWrapped = false
        }
        updateRange (buffer.scrollTop)
        updateRange (buffer.scrollBottom)
        informLineChangeInterval(buffer.scrollTop, buffer.scrollBottom)
    }
    
    // ESC D Index (Index is 0x84) - IND
    func cmdIndex ()
    {
        restrictCursor()
        
        let buffer = self.buffer
        let newY = buffer.y + 1
        if newY > buffer.scrollBottom {
            scroll ()
        } else {
            buffer.y = newY
        }
        // If the end of the line is hit, prevent this action from wrapping around to the next line
        if buffer.x > cols {
            buffer.x -= 1
        }
    }
    
    var blankLine: BufferLine = BufferLine(cols: 0)

    /// Scrolls content within horizontal margins only, preserving content outside the margins.
    /// Used for tmux split panes where each pane has its own margin region.
    /// - Parameters:
    ///   - up: If true, content moves up (bottom line cleared). If false, content moves down (top line cleared).
    ///   - topRow: The absolute top row of the scroll region (yBase + scrollTop)
    ///   - bottomRow: The absolute bottom row of the scroll region (yBase + scrollBottom)
    ///   - fillData: The character data to fill cleared cells with
    func scrollWithinHorizontalMargins(up: Bool, topRow: Int, bottomRow: Int, fillData: CharData) {
        let marginWidth = buffer.marginRight - buffer.marginLeft + 1

        if up {
            // content moves up: copy from row+1 to row, clear bottom
            for row in topRow..<bottomRow {
                let sourceLine = buffer.lines[row + 1]
                let targetLine = buffer.lines[row]
                targetLine.copyFrom(sourceLine,
                                  srcCol: buffer.marginLeft,
                                  dstCol: buffer.marginLeft,
                                  len: marginWidth)
            }
            buffer.lines[bottomRow].fill(with: fillData,
                                        atCol: buffer.marginLeft,
                                        len: marginWidth)
        } else {
            // content moves down: copy from row-1 to row, clear top
            for row in stride(from: bottomRow, to: topRow, by: -1) {
                let sourceLine = buffer.lines[row - 1]
                let targetLine = buffer.lines[row]
                targetLine.copyFrom(sourceLine,
                                  srcCol: buffer.marginLeft,
                                  dstCol: buffer.marginLeft,
                                  len: marginWidth)
            }
            buffer.lines[topRow].fill(with: fillData,
                                     atCol: buffer.marginLeft,
                                     len: marginWidth)
        }
    }

    public func scroll (isWrapped: Bool = false)
    {
#if xxx_DEBUG
        print("scroll: isWrapped = \(isWrapped)")
#endif

        let buffer = self.buffer
        var newLine = blankLine
        if newLine.count != cols || newLine [0].attribute != eraseAttr () {
            newLine = buffer.getBlankLine (attribute: eraseAttr (), isWrapped: isWrapped)
            blankLine = newLine
        }
        newLine.isWrapped = isWrapped

        let topRow = buffer.yBase + buffer.scrollTop
        let bottomRow = buffer.yBase + buffer.scrollBottom

        // how this scroll renumbers buffer.lines, which kitty placements are anchored to
        enum KittyRowEffect {
            case none
            case inPlace (left: Int, right: Int)
            case shift (from: Int, through: Int, by: Int)
        }
        var kittyRowEffect = KittyRowEffect.none

        if hasHorizontalMargins {
            // scroll within margins only, preserving content outside (for tmux split panes)
            scrollWithinHorizontalMargins(up: true, topRow: topRow, bottomRow: bottomRow, fillData: newLine[0])
            kittyRowEffect = .inPlace (left: buffer.marginLeft, right: buffer.marginRight)
        } else if buffer.scrollTop == 0 {
            // Determine whether the buffer is going to be trimmed after insertion.
            let willBufferBeTrimmed = buffer.lines.isFull

            // Insert the line using the fastest method
            if bottomRow == buffer.lines.count - 1 {
                if willBufferBeTrimmed {
                    buffer.lines.recycle ()
                    // the oldest line is gone, every index moves up one
                    kittyRowEffect = .shift (from: Int.min, through: Int.max, by: -1)
                } else {
                    buffer.lines.push (BufferLine (from: newLine))
                }
            } else {
                buffer.lines.splice (start: bottomRow + 1, deleteCount: 0,
                                     items: [BufferLine (from: newLine)],
                                     change: updateLine)
                // a line inserted below the region pushes the lines under it down one,
                // unless the list is full, when the oldest line drops and the lines
                // down to the region's bottom move up one instead
                kittyRowEffect = willBufferBeTrimmed
                    ? .shift (from: Int.min, through: bottomRow, by: -1)
                    : .shift (from: bottomRow + 1, through: Int.max, by: 1)
            }

            // Only adjust ybase and ydisp when the buffer is not trimmed
            if !willBufferBeTrimmed {
                buffer.yBase += 1
                // Only scroll the ydisp with ybase if the user has not scrolled up
                if !userScrolling {
                    buffer.yDisp += 1
                }
            } else {
                if buffer.hasScrollback {
                    buffer.linesTop += 1
                }

                // When the buffer is full and the user has scrolled up, keep the text
                // stable unless ydisp is right at the top
                if userScrolling {
                    buffer.yDisp = max (buffer.yDisp - 1, 0)
                }
            }
        } else {
            // scrollTop is non-zero which means no line will be going to the
            // scrollback, instead we can just shift them in-place.
            let scrollRegionHeight = bottomRow - topRow + 1 /*as it's zero-based*/
            if scrollRegionHeight > 1 {
                buffer.lines.shiftElements (start: topRow + 1, count: scrollRegionHeight - 1, offset: -1)
            }
            buffer.lines [bottomRow] = BufferLine (from: newLine)
            kittyRowEffect = .inPlace (left: 0, right: cols - 1)
        }

        // Move the viewport to the bottom of the buffer unless the user is
        // scrolling.
        if !userScrolling {
            buffer.yDisp = buffer.yBase
        }

        if hasKittyPlacements {
            switch kittyRowEffect {
            case .none:
                break
            case .inPlace (let left, let right):
                scrollKittyPlacementsInMargins (top: topRow, bottom: bottomRow, left: left, right: right, delta: -1)
            case .shift (let from, let through, let delta):
                shiftKittyPlacementRows (from: from, through: through, by: delta)
            }
        }

        //buffer.dump ()
        // Flag rows that need updating
        updateRange (buffer.scrollTop, scrolling: true)
        updateRange (buffer.scrollBottom, scrolling: true)
        
        if true || !buffer.hasScrollback {
            informLineChangeInterval(buffer.scrollTop, buffer.scrollBottom)
        }

        /**
         * This event is emitted whenever the terminal is scrolled.
         * The one parameter passed is the new y display position.
         *
         * @event scroll
         */
        tdel.scrolled(source: self, yDisp: buffer.yDisp)
    }
        
    public func emitLineFeed ()
    {
        tdel.linefeed(source: self)
    }
    
    //
    // ESC n
    // ESC o
    // ESC |
    // ESC }
    // ESC ~
    //   DEC mnemonic: LS (https://vt100.net/docs/vt510-rm/LS.html)
    //   When you use a locking shift, the character set remains in GL or GR until
    //   you use another locking shift. (partly supported)
    //
    func setgLevel (_ v: UInt8)
    {
        gLevel = v
        objc_sync_enter(CharSets.allLocker)
        if let cs = CharSets.all [v] {
            charset = cs
        } else {
            charset = nil
        }
        objc_sync_exit(CharSets.allLocker)
    }
    
    //
    // ESC % @
    // ESC % G
    //   Select default character set. UTF-8 is not supported (string are unicode anyways)
    //   therefore ESC % G does the same.
    //
    func cmdSelectDefaultCharset ()
    {
        setgLevel (0)
        setgCharset (0, charset: CharSets.defaultCharset)
    }

    //
    // ESC c
    //   DEC mnemonic: RIS (https://vt100.net/docs/vt510-rm/RIS.html)
    //   Reset to initial state.
    //
    func cmdReset ()
    {
            parser.reset ()
            resetToInitialState ()
    }
            
    //
    // ESC >
    //   DEC mnemonic: DECKPNM (https://vt100.net/docs/vt510-rm/DECKPNM.html)
    //   Enables the keypad to send numeric characters to the host.
    //
    func cmdKeypadNumericMode ()
    {
            applicationKeypad = false
            syncScrollArea ()
    }
                    
    //
    // ESC =
    //   DEC mnemonic: DECKPAM (https://vt100.net/docs/vt510-rm/DECKPAM.html)
    //   Enables the numeric keypad to send application sequences to the host.
    //
    func cmdKeypadApplicationMode ()
    {
            applicationKeypad = true
            syncScrollArea ()
    }

    func eraseAttr () -> Attribute
    {
        Attribute (fg: CharData.defaultAttr.fg, bg: curAttr.bg, style: CharData.defaultAttr.style)
    }
    
    func setgCharset (_ v: UInt8, charset: [UInt8: String]?)
    {
        objc_sync_enter(CharSets.allLocker)
        CharSets.all [v] = charset
        objc_sync_exit(CharSets.allLocker)
        
        if gLevel == v {
            self.charset = charset
        }
    }
    
    public func resize (cols: Int, rows: Int)
    {
        let newCols = max (cols, MINIMUM_COLS)
        let newRows = max (rows, MINIMUM_ROWS)
        if newCols == self.cols && newRows == self.rows {
            return
        }
        let oldCols = self.cols
        buffers.resize(newColumns: newCols, newRows: newRows)
        self.cols = newCols
        self.rows = newRows
        options.cols = newCols
        options.rows = newRows
        buffers.normal.setupTabStops (index: oldCols)
        buffers.alt.setupTabStops (index: oldCols)
        refresh (startRow: 0, endRow: self.rows - 1)
    }
    
    func syncScrollArea ()
    {
        // This should call the viewport sync-scroll-area
    }

    /**
     * Registers that the region between startRow and endRow was modified and needs to be updated by the
     */
    public func refresh (startRow: Int, endRow: Int)
    {
        // TO BE HONEST - This probably should not be called directly,
        // instead the view shoudl after feeding data, determine if there is a need
        // to refresh based on the parameters provided for refresh ranges, and then
        // update, to avoid the backend rtiggering this multiple times.

        updateRange (startRow)
        updateRange (endRow)
        informLineChangeInterval(startRow, endRow)
    }
    
    public func showCursor ()
    {
        if cursorHidden == false {
            return
        }
        cursorHidden = false
        //refresh (startRow: buffer.y, endRow: buffer.y)
        tdel.showCursor (source: self)
    }
    
    public func hideCursor ()
    {
        if cursorHidden {
            return
        }
        cursorHidden = true
        tdel.hideCursor(source: self)
    }

    // Encode button and position to characters
    func encodeMouseUtf (data: inout [UInt8], ch: Int)
    {
        if ch == 2047 {
            data.append(0)
            return
        }
        if ch < 127 {
            data.append (UInt8(ch))
        } else {
            let rc = ch > 2047 ? 2047 : ch
            data.append (0xc0 | (UInt8 (rc >> 6)))
            data.append (0x80 | (UInt8 (rc & 0x3f)))
        }
    }
    
    /**
     * Encodes the button action in the format expected by the client
     * - Parameter button: The button to encode
     * - Parameter release: `true` if this is a mouse release event
     * - Parameter shift: `true` if the shift key is pressed
     * - Parameter meta: `true` if the meta/alt key is pressed
     * - Parameter control: `true` if the control key is pressed
     * - Returns: the encoded value for `sendEvent` or `sendMotion`. A release keeps
     * the button and carries a marker they remove, so SGR can report which button
     * was released
     */
    public func encodeButton (button: Int, release: Bool, shift: Bool, meta: Bool, control: Bool) -> Int
    {
        var value: Int

        switch (button) {
        case 0:
            value = 0
        case 1:
            value = 1
        case 2:
            value = 2
        case 4:
            value = 64
        case 5:
            value = 65
        default:
            // a release of no button is how motion with no button held is encoded
            value = release ? 3 : 0
        }
        if release {
            value |= Terminal.mouseReleaseMarker
        }
        if mouseMode.sendsModifiers() {
            if shift {
                value |= 4
            }
            if meta {
                value |= 8
            }
            if control {
                value |= 16
            }
        }
        return value
    }

    // never sent, it tells sendEvent that a value from encodeButton is a release.
    // SGR reports the released button the way xterm does, and tmux 3.5 and 3.6
    // need that: a click whose release says button 3 matches no MouseUp key and
    // is dropped before the pane sees it. the legacy encodings cannot name the
    // button and send 3
    private static let mouseReleaseMarker = 1 << 16

    /**
     * Sends a mouse event for a specific button at the specific location
     * - Parameter buttonFlags: Button flags encoded in Cb mode.
     * - Parameter x: X coordinate for the event
     * - Parameter y: Y coordinate for the event
     */
    public func sendEvent (buttonFlags: Int, x: Int, y: Int)
    {
        // an application discards a report that falls outside the grid, and the
        // pointer leaving the terminal mid-drag then loses the button release:
        // tmux drops a drag end sent for row 0 and stays in copy mode with the
        // selection hanging. clamp to the edge, which is what xterm reports when
        // the pointer is dragged out of the window
        let x = min(max(0, x), max(0, cols - 1))
        let y = min(max(0, y), max(0, rows - 1))

        // flags that did not come from encodeButton are read the legacy way,
        // where button 3 means released
        let marked = (buttonFlags & Terminal.mouseReleaseMarker) != 0
        var buttonFlags = buttonFlags & ~Terminal.mouseReleaseMarker
        let isRelease = (buttonFlags & 32) == 0 && (marked || (buttonFlags & 3) == 3)
        if marked && mouseProtocol != .sgr {
            buttonFlags = (buttonFlags & ~(3 | 64 | 128)) | 3
        }
#if DEBUG
        NSLog("sendEvent: buttonFlags=\(buttonFlags), release=\(isRelease), x=\(x), y=\(y), protocol=\(mouseProtocol)")
#endif

        //print ("got \(mouseProtocol)")
        switch mouseProtocol {
        case .x10:
            sendResponse(cc.CSI, "M", [UInt8(buttonFlags+32), min (UInt8(255), UInt8(32 + x+1)),
                                       min (UInt8(255), UInt8(32+y+1))])
        case .sgr:
            let finalChar = isRelease ? "m" : "M"
            sendResponse(cc.CSI, "<\(buttonFlags);\(x + 1);\(y + 1)\(finalChar)")
        case .urxvt:
            sendResponse(cc.CSI, "\(buttonFlags+32);\(x+1);\(y+1)M");
        case .utf8:
            var buffer: [UInt8] = [UInt8 (ascii: "M")]
            encodeMouseUtf(data: &buffer, ch: buttonFlags+32)
            encodeMouseUtf (data: &buffer, ch: x+33)
            encodeMouseUtf (data: &buffer, ch: y+33)
            sendResponse(cc.CSI, buffer)
        }
    }
    
    /**
     * Sends a mouse motion event for a specific button at the specific location
     * - Parameter buttonFlags: Button flags encoded in Cb mode.
     * - Parameter x: X coordinate for the event
     * - Parameter y: Y coordinate for the event
     */
    public func sendMotion (buttonFlags: Int, x: Int, y: Int)
    {
        sendEvent(buttonFlags: buttonFlags+32, x: x, y: y)
    }
    
    static var matchColorCache : [Int:Int] = [:]
    func matchColor (_ r1: Int, _ g1: Int, _ b1: Int) -> Int32
    {
        // TODO
        abort ()
    }
    
    var terminalTitle: String = ""              // The Xterm terminal title
    var iconTitle: String = ""                  // The Xterm minimized window title
    var terminalTitleStack: [String] = []
    var terminalIconStack: [String] = []
    
    public func setTitle (text: String)
    {
        terminalTitle = text
        tdel.setTerminalTitle(source: self, title: text)
    }

    public func setIconTitle (text: String)
    {
        iconTitle = text
        tdel.setTerminalIconTitle(source: self, title: text)
    }

    func reverseIndex ()
    {
        restrictCursor()
        if buffer.y == buffer.scrollTop {
            // possibly move the code below to term.reverseScroll()
            // test: echo -ne '\e[1;1H\e[44m\eM\e[0m'
            // blankLine(true) is xterm/linux behavior
            let topRow = buffer.y + buffer.yBase
            let bottomRow = buffer.scrollBottom + buffer.yBase

            if hasHorizontalMargins {
                // reverse scroll within margins only, preserving content outside (for tmux split panes)
                let fillData = CharData(attribute: eraseAttr(), char: " ")
                scrollWithinHorizontalMargins(up: false, topRow: topRow, bottomRow: bottomRow, fillData: fillData)
            } else {
                // a one-line scroll region has nothing to shift down, and
                // shiftElements requires count > 0. The blank line below still
                // applies, which is the whole of a reverse index in that case.
                // This mirrors the guard the forward scroll already has.
                let scrollRegionHeight = buffer.scrollBottom - buffer.scrollTop
                if scrollRegionHeight > 0 {
                    buffer.lines.shiftElements (start: topRow, count: scrollRegionHeight, offset: 1)
                }
                buffer.lines [topRow] = buffer.getBlankLine (attribute: eraseAttr ())
            }
            if hasKittyPlacements {
                scrollKittyPlacementsInMargins (top: topRow, bottom: bottomRow,
                                                left: hasHorizontalMargins ? buffer.marginLeft : 0,
                                                right: hasHorizontalMargins ? buffer.marginRight : cols - 1,
                                                delta: 1)
            }
            updateRange (buffer.scrollTop)
            updateRange (buffer.scrollBottom)
            informLineChangeInterval(buffer.scrollTop, buffer.scrollBottom)
        } else if buffer.y > 0 {
            // above the scroll region the cursor stops at the top row, as in xterm
            buffer.y -= 1
        }
    }
    
    /**
     * Provides a baseline set of environment variables that would be useful to run the terminal,
     * you can customzie these accordingly.
     * - Returns:
     */
    public static func getEnvironmentVariables (termName: String? = nil) -> [String]
    {
        var l : [String] = []
        let t = termName == nil ? "xterm-256color" : termName!
        l.append ("TERM=\(t)")
        
        // Without this, tools like "vi" produce sequences that are not UTF-8 friendly
        l.append ("LANG=en_US.UTF-8")
        let env = ProcessInfo.processInfo.environment
        for x in ["LOGNAME", "USER", "DISPLAY", "LC_TYPE", "USER", "HOME" /* "PATH" */ ] {
            if env.keys.contains(x) {
                l.append ("\(x)=\(env[x]!)")
            }
        }
        return l
    }
}

/// delegate for tmux control mode lifecycle events
public protocol TerminalTmuxDelegate: AnyObject {
    func tmuxModeStarted(source: Terminal)
    func tmuxModeEnded(source: Terminal)
    func tmuxSessionChanged(source: Terminal, sessionId: String, sessionName: String)
    func tmuxWindowRenamed(source: Terminal, windowId: String, name: String)
    /// called when %output data has been processed for a pane
    func tmuxPaneOutput(source: Terminal)
    /// called when all pending resize commands have completed (their %end
    /// blocks arrived); the client can now send capture-pane knowing the
    /// pane has been resized and SIGWINCH has been delivered
    func tmuxResizeCompleted(source: Terminal)
    /// called on each `%subscription-changed` notification from tmux; routing
    /// by id lets the client split one notification stream across multiple
    /// subscriptions (e.g. title, cwd). windowId / paneId may be "-" for
    /// session-scoped subscriptions.
    func tmuxSubscriptionChanged(source: Terminal, id: String, sessionId: String, windowId: String, paneId: String, value: String)
    /// called on each `%layout-change`; carries the window's effective cols
    /// and rows as resolved by tmux. When multiple clients are attached,
    /// this is the size of the smallest client — i.e. the actual size of
    /// the drawn content, which may be smaller than our view.
    /// `hasSplits` is true when the layout string contains any split container
    /// (`{` or `[`), i.e. the window has more than one pane. This is a proxy,
    /// not an exact count — clients that need the pane count should query
    /// `#{window_panes}` separately.
    func tmuxLayoutChanged(source: Terminal, windowId: String, cols: Int, rows: Int, hasSplits: Bool)
    /// called on `%session-window-changed` / `%window-pane-changed`, i.e. when
    /// the active window or pane changed server-side (for example via the tmux
    /// prefix key typed into the pane). the newly active pane's content is not
    /// in the buffer and should be re-captured, and an SFSTATE query should
    /// refresh `currentTmuxPaneId` so its output passes the active-pane filter.
    func tmuxActiveWindowChanged(source: Terminal)
    /// called with OSC 6 (agent hooks), 133 (prompt marks) and 7501 (program status)
    /// sequences from panes other than the current one, whose output is otherwise
    /// dropped. `content` is what follows the code and its semicolon, and only valid
    /// during the call, which runs where the terminal is fed
    func tmuxBackgroundPaneOsc(source: Terminal, paneId: String, code: Int, content: ArraySlice<UInt8>)
    /// called on `%window-close` and `%unlinked-window-close`
    func tmuxWindowClosed(source: Terminal, windowId: String)
    /// called when `currentTmuxPaneId` changed, nil while control mode (re)starts
    func tmuxCurrentPaneChanged(source: Terminal, paneId: String?)
}

public extension TerminalTmuxDelegate {
    func tmuxPaneOutput(source: Terminal) {}
    func tmuxResizeCompleted(source: Terminal) {}
    func tmuxSubscriptionChanged(source: Terminal, id: String, sessionId: String, windowId: String, paneId: String, value: String) {}
    func tmuxLayoutChanged(source: Terminal, windowId: String, cols: Int, rows: Int, hasSplits: Bool) {}
    func tmuxActiveWindowChanged(source: Terminal) {}
    func tmuxBackgroundPaneOsc(source: Terminal, paneId: String, code: Int, content: ArraySlice<UInt8>) {}
    func tmuxWindowClosed(source: Terminal, windowId: String) {}
    func tmuxCurrentPaneChanged(source: Terminal, paneId: String?) {}
}

// Default implementations
public extension TerminalDelegate {
    func cursorStyleChanged (source: Terminal, newStyle: CursorStyle)
    {
        // Do nothing
    }
    
    func setTerminalTitle (source: Terminal, title: String) {
        // Do nothing
    }

    func setTerminalIconTitle (source: Terminal, title: String) {
        // nothing
    }
    
    func scrolled(source: Terminal, yDisp: Int) {
        // nothing
    }
    
    func linefeed(source: Terminal) {
        // nothing
    }
    
    func bufferActivated(source: Terminal) {
        // nothing
    }

    func synchronizedOutputModeChanged(source: Terminal, enabled: Bool) {
        // nothing
    }

    func windowCommand(source: Terminal, command: Terminal.WindowManipulationCommand) -> [UInt8]? {
        // no special handling
        return nil
    }

    func cellSizeInPixels(source: Terminal) -> (width: Int, height: Int)? {
        // unknown
        return nil
    }

    func exactCellSizeInPixels(source: Terminal) -> (width: Double, height: Double)? {
        // the rounded size
        return nil
    }

    func kittyAnimationTimerRequested(source: Terminal, deadlineUptimeNanoseconds: UInt64, serial: UInt64) {
        // nothing
    }

    func sizeChanged(source: Terminal) {
        // nothing
    }
    
    func bell (source: Terminal){
        // nothing
    }
    
    func isProcessTrusted (source: Terminal) -> Bool {
        return true
    }
    
    func selectionChanged (source: Terminal){
        // nothing
    }
    
    func showCursor(source: Terminal) {
        // nothing
    }

    func hideCursor(source: Terminal) {
        // nothing
    }

    func mouseModeChanged(source: Terminal) {
    }

    func hostCurrentDirectoryUpdated (source: Terminal) {
    }
    
    func hostCurrentDocumentUpdated (source: Terminal) {
    }
    
    func colorChanged (source: Terminal, idx: Int?) {
        
    }
    
    func getColors (source: Terminal) -> (foreground: TermColor, background: TermColor)
    {
        return (source.foregroundColor, source.backgroundColor)
    }

    func getCursorColor (source: Terminal) -> TermColor?
    {
        return nil
    }

    func getPaletteColor (source: Terminal, index: Int) -> TermColor
    {
        guard index >= 0 && index < source.ansiColors.count else {
            return source.foregroundColor
        }
        return source.ansiColors [index]
    }

    func setForegroundColor (source: Terminal, color: TermColor)
    {
        source.foregroundColor = color
    }
    
    func setBackgroundColor (source: Terminal, color: TermColor)
    {
        source.backgroundColor = color
    }
    
    func iTermContent (source: Terminal, _ content: String) {
        
    }
    
    func clipboardCopy(source: Terminal, _ content: Data) {
        
    }
    
    func notify(source: Terminal, _ title: String, _ body: String) {

    }

    func desktopNotification(source: Terminal, _ notification: DesktopNotification) {
        notify(source: source, notification.title, notification.body)
    }

    func progressUpdate(source: Terminal, state: ProgressState, progress: Int) {

    }

    func programStatusChanged(source: Terminal, records: [TerminalProgramStatus]) {
    }

}

extension UInt8 {
    // ascii codes 48 '0' through 57 '9' return as their digit
    var digit: Int? {
        guard self >= 48 && self <= 59 else {
            return nil
        }
        return Int(self) - 48
    }
}

extension ArraySlice where Element == UInt8 {
    func hasPrefix(_ string: String) -> Bool {
        var k = 0
        for char in string {
            guard k < count else { return false }

            if self[startIndex+k] != char.asciiValue {
                return false
            }

            k += 1
        }
        return true
    }


#if DEBUG
    // this call is expensive and should be used for debugging only
    var asDebugString: String? {
        var nullTerminated = [UInt8](self)
        nullTerminated.append(0)
        let string = String(cString: nullTerminated)
        
        var escaped = ""
        for c in string {
            if let ascii = c.asciiValue,
               ascii < 32 || c == "\\" || c == "\"" {
                
                switch c {
                case "\n":
                    escaped += "\\n"
                case "\r":
                    escaped += "\\r"
                case "\r\n":
                    escaped += "\\r\\n"
                case "\t":
                    escaped += "\\t"
                case "\\":
                    escaped += "\\\\"
                case "\"":
                    escaped += "\\\""
                case "\u{1b}":
                    escaped += "\\e"
                    
                default:
                    escaped += String(format: "\\x%02x", ascii)
                }
                
            } else {
                escaped += "\(c)"
            }
        }
        return escaped
    }
#endif
}

extension Array where Element == UInt8 {
    // replace existing sequences of bytes corresponding to ascii encoding of from
    // with ascii encoding of to where nothing happens if strings are not pure 7-bit ascii
    mutating func replace(_ from: String, _ to: String) {
        // fast exit if first element of from is missing
        guard let first = from.first?.asciiValue,
              contains(first) else {
            return
        }
        
        // we can do work on ascii sequences
        guard from.allSatisfy({ $0.asciiValue != nil }),
              to.allSatisfy({ $0.asciiValue != nil }) else {
            return
        }
        let pattern = from.map({ $0.asciiValue! })
        let replacement = to.map({ $0.asciiValue! })
        // the replacement is written back over the end of a match below
        guard !pattern.isEmpty, replacement.count <= pattern.count, pattern != replacement else {
            return
        }

        // nothing to replace is the common case, which leaves the array untouched
        guard var k = Self.firstMatch(pattern, in: self, from: 0) else {
            return
        }

        // one pass copying each byte once, where replacing inside the array moved
        // the rest of it for every match
        var input = self
        var output = [UInt8]()
        output.reserveCapacity(count)
        output.append(contentsOf: input[0..<k])
        while k + pattern.count <= input.count {
            if Self.matches(pattern, in: input, at: k) {
                // the replacement is scanned again as the in place version did, so it can
                // start another match, which is how a nested passthrough wrapper unwraps
                let start = k + pattern.count - replacement.count
                input.replaceSubrange(start..<(k + pattern.count), with: replacement)
                k = start
            } else {
                output.append(input[k])
                k += 1
            }
        }
        output.append(contentsOf: input[k...])
        self = output
    }

    private static func matches(_ pattern: [UInt8], in bytes: [UInt8], at k: Int) -> Bool {
        for i in 0..<pattern.count where pattern[i] != bytes[k + i] {
            return false
        }
        return true
    }

    private static func firstMatch(_ pattern: [UInt8], in bytes: [UInt8], from start: Int) -> Int? {
        var k = start
        while k + pattern.count <= bytes.count {
            guard let candidate = bytes[k...].firstIndex(of: pattern[0]),
                  candidate + pattern.count <= bytes.count else {
                return nil
            }
            if matches(pattern, in: bytes, at: candidate) {
                return candidate
            }
            k = candidate + 1
        }
        return nil
    }
}
