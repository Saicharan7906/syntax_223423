# CHICHA - Product Specification Document

> **"The sarcastic AI assistant that remembers everything you forget"**

## Overview

**Product Name:** CHICHA
**Platform:** macOS (native app)
**Tech Stack:** Swift, SwiftUI, Core Data, Vision Framework, Claude API

### Problem Statement

You're a busy founder juggling multiple ventures, a relationship, and countless commitments. Important dates slip through the cracks. Promises made to your girlfriend get buried under work. You need something that watches your back, remembers for you, and isn't afraid to verbally slap you when you're about to screw up.

### Solution

CHICHA is a native macOS assistant that:
- Continuously monitors your screen
- Stores categorized memories with smart scheduling
- Delivers escalating sarcastic reminders via pre-recorded voice lines

It's part memory bank, part accountability partner, part roast machine.

---

## Core Value Propositions

1. **Never forget relationship commitments** — Specifically tracks girlfriend-related promises and dates
2. **Context-aware capture** — Watches your screen and intelligently extracts commitments
3. **Escalating accountability** — Reminder intensity increases as deadlines approach
4. **Instant recall** — Natural language queries to retrieve any stored memory
5. **Personality-driven UX** — Sarcastic voice makes reminders memorable and engaging

---

## Feature Specification

### 1. Memory System

#### 1.1 Memory Categories

| Category | Icon | Description | Priority Weight |
|----------|------|-------------|-----------------|
| Girlfriend Stuff | `heart.fill` | Anything related to relationship — dates, promises, preferences | **Highest** |
| Work/Meetings | `briefcase.fill` | Professional commitments, calls, deadlines | High |
| Promises | `handshake.fill` | Commitments made to anyone | High |
| Important Dates | `gift.fill` | Birthdays, anniversaries, recurring events | High |
| Random/Misc | `note.text` | Everything else | Normal |

#### 1.2 Memory Object Structure

```swift
struct Memory {
    id: UUID
    content: String                    // what to remember
    category: Category
    created_at: DateTime
    due_date: DateTime?                // optional — for reminders
    due_time: Time?                    // optional — specific time
    is_recurring: Bool
    recurrence_pattern: String?        // daily/weekly/monthly/yearly
    is_permanent: Bool                 // exempt from 3-month cleanup
    source: Source                     // manual/screen_capture/chat
    context: String?                   // additional context from screen
    reminder_status: Status            // pending/reminded/missed/completed
    roast_level_override: Int?         // 1-5, optional manual override
}
```

#### 1.3 Retention Policy

- **Default retention:** 3 months from creation
- **Permanent flag:** User can mark memories as permanent (birthdays, anniversaries)
- **Auto-cleanup:** Background job purges expired memories weekly

---

### 2. Roast Level System

#### 2.1 Escalation Matrix

| Level | Name | Time Before Due | Notification Type | Voice Tone |
|-------|------|-----------------|-------------------|------------|
| 1 | Whisper | 2+ days | Silent badge + optional audio | Gentle, friendly |
| 2 | Nudge | 1 day (24h) | Subtle popup + audio | Slightly concerned |
| 3 | Push | 2-6 hours | Prominent popup + audio | Urgent, firm |
| 4 | Roast | < 1 hour | Fullscreen takeover + loud audio | Aggressive, sarcastic |
| 5 | Brutal | Missed | Persistent notification + audio | Disappointed, savage |

#### 2.2 Category Multiplier

- **Girlfriend Stuff:** Escalates one level faster (2 days → Level 2)
- **Work/Meetings:** Standard escalation
- **Everything else:** Standard escalation

#### 2.3 Voice Line Bank Structure

```
/Resources/Audio/
├── gentle/
│   ├── gentle_01.mp3
│   ├── gentle_02.mp3
│   └── ...
├── nudge/
│   ├── nudge_01.mp3
│   ├── nudge_02.mp3
│   └── ...
├── aggressive/
│   ├── aggressive_01.mp3
│   ├── aggressive_02.mp3
│   └── ...
├── roast/
│   ├── roast_01.mp3
│   ├── roast_02.mp3
│   └── ...
└── missed/
    ├── missed_01.mp3
    ├── missed_02.mp3
    └── ...
```

---

### 3. User Interface

#### 3.1 Mini Widget (Always Visible)

| Property | Value |
|----------|-------|
| Position | Bottom-right corner (configurable) |
| Size | 60x60px circular |
| Click action | Opens chat panel |
| Drag | Repositionable |

**Widget States (using SF Symbols):**

| State | Icon | Description |
|-------|------|-------------|
| Idle | `face.smiling` | Nothing pending |
| Watching | `eye` | Actively processing screen |
| Pending | `clock` | Has reminders coming up (subtle pulse) |
| Urgent | `exclamationmark.triangle` | Reminder due soon (aggressive pulse) |
| Missed | `xmark.circle` | You screwed up |

#### 3.2 Chat Panel

| Property | Value |
|----------|-------|
| Trigger | Click widget OR `Cmd + Shift + C` |
| Position | Slides out from widget location |
| Size | 350px wide × 500px tall |

**Components:**
- Header with CHICHA branding + close button
- Chat history (scrollable)
- Input field with send button
- Quick actions: "What's pending?" / "Today's reminders" / "Add memory"

#### 3.3 Notification Popup

- **Levels 1-3:** Standard macOS notification style
- **Level 4 (Roast):** Custom overlay, center screen, requires dismissal
- **Level 5 (Brutal):** Persistent banner until acknowledged

#### 3.4 Settings Panel

**Access:** Right-click widget → Settings

**Options:**
- Hotkey customization
- Widget position
- Roast level sensitivity
- Category management
- Screen watching toggle (apps to ignore)
- Voice volume
- Do Not Disturb schedule

---

### 4. Screen Watching System

#### 4.1 Capture Mechanism

| Property | Value |
|----------|-------|
| Frequency | Every 5 seconds (configurable) |
| Method | `CGWindowListCreateImage` for screen capture |
| Processing | Vision framework OCR |
| Privacy | All processing local, no cloud upload |

#### 4.2 Intelligence Layer

**LLM Analysis:** Claude API to understand context

**Detection Targets:**
- Dates and times mentioned
- Promises/commitments ("I'll do X", "Don't forget Y", "Let's meet on Z")
- Questions requiring follow-up
- Relationship-related messages (prioritized)

#### 4.3 Detection Flow

```
Screen Capture → OCR Text Extraction → LLM Analysis →
  ├─→ No actionable content → Discard
  └─→ Potential memory detected → User confirmation popup
```

---

### 5. Chat Interface & NLP

#### 5.1 Supported Intents

| Intent | Example Phrases | Action |
|--------|-----------------|--------|
| Add Memory | "Remember that...", "Save this...", "Don't let me forget..." | Create new memory |
| Query Memory | "What did she say about...", "When is...", "What did I promise..." | Search and retrieve |
| List Pending | "What's coming up?", "Today's reminders", "This week" | List filtered memories |
| Mark Complete | "Done with X", "I did it", "Mark X complete" | Update status |
| Delete Memory | "Forget about X", "Delete the reminder for..." | Remove memory |
| Snooze | "Remind me later", "Snooze for 2 hours" | Reschedule |
| Suggest | "What should I do?", "Any suggestions?" | Context-aware recommendations |

#### 5.2 Response Personality

- Always sarcastic but helpful
- References past failures when relevant ("Last time you said that, you forgot within 2 hours")
- Celebrates wins occasionally ("Look at you, actually remembering something!")
- Girlfriend-related queries get extra attention and detail

---

### 6. Calendar Integration

#### 6.1 Sync Behavior

| Property | Value |
|----------|-------|
| Direction | CHICHA → Calendar (one-way by default) |
| Calendar | Default macOS Calendar app via EventKit |
| Event creation | Optional per-memory ("Add to calendar?") |

#### 6.2 Event Format

```
Title: [CHICHA] {Memory content truncated}
Notes: Full memory content + category + source
Alert: Based on roast level timing
```

---

## Technical Architecture

### System Diagram

```
┌─────────────────────────────────────────────────────────────────┐
│                         CHICHA APP                               │
├─────────────────────────────────────────────────────────────────┤
│  ┌─────────────┐  ┌─────────────┐  ┌─────────────────────────┐  │
│  │   UI Layer  │  │Screen Watch │  │    Reminder Engine      │  │
│  │             │  │   Service   │  │                         │  │
│  │ - Widget    │  │             │  │ - Scheduler             │  │
│  │ - Chat      │  │ - Capture   │  │ - Escalation Logic      │  │
│  │ - Settings  │  │ - OCR       │  │ - Notification Dispatch │  │
│  │ - Popups    │  │ - LLM Call  │  │ - Voice Playback        │  │
│  └──────┬──────┘  └──────┬──────┘  └────────────┬────────────┘  │
│         │                │                      │                │
│         └────────────────┼──────────────────────┘                │
│                          │                                       │
│                    ┌─────▼─────┐                                 │
│                    │   Core    │                                 │
│                    │  Service  │                                 │
│                    │           │                                 │
│                    │ - Memory  │                                 │
│                    │   CRUD    │                                 │
│                    │ - NLP     │                                 │
│                    │   Router  │                                 │
│                    │ - Search  │                                 │
│                    └─────┬─────┘                                 │
│                          │                                       │
│         ┌────────────────┼────────────────┐                      │
│         │                │                │                      │
│   ┌─────▼─────┐   ┌──────▼──────┐  ┌──────▼──────┐              │
│   │ Core Data │   │ Claude API  │  │  EventKit   │              │
│   │ (Local)   │   │  (Remote)   │  │ (Calendar)  │              │
│   └───────────┘   └─────────────┘  └─────────────┘              │
└─────────────────────────────────────────────────────────────────┘
```

### Project Structure (Planned)

```
ChiCha/
├── App/
│   ├── ChiChaApp.swift              # App entry point
│   └── AppDelegate.swift            # Menu bar, lifecycle
│
├── Core/
│   ├── Models/
│   │   ├── Memory.swift             # Memory entity
│   │   ├── Category.swift           # Category enum
│   │   ├── RoastLevel.swift         # Escalation levels
│   │   └── ReminderStatus.swift     # Status enum
│   │
│   ├── Services/
│   │   ├── MemoryService.swift      # CRUD operations
│   │   ├── ReminderEngine.swift     # Scheduling & escalation
│   │   ├── ScreenWatcher.swift      # Screen capture & OCR
│   │   ├── ClaudeService.swift      # LLM API integration
│   │   ├── AudioService.swift       # Voice playback
│   │   ├── CalendarService.swift    # EventKit integration
│   │   └── NotificationService.swift # System notifications
│   │
│   └── Persistence/
│       ├── Persistence.swift        # Core Data stack
│       └── ChiCha.xcdatamodeld      # Data model
│
├── UI/
│   ├── Widget/
│   │   ├── WidgetView.swift         # Floating widget
│   │   └── WidgetState.swift        # Widget state management
│   │
│   ├── Chat/
│   │   ├── ChatView.swift           # Chat panel
│   │   ├── ChatBubble.swift         # Message bubbles
│   │   └── QuickActions.swift       # Quick action buttons
│   │
│   ├── Settings/
│   │   └── SettingsView.swift       # Settings panel
│   │
│   └── Notifications/
│       ├── RoastPopup.swift         # Level 4 overlay
│       └── BrutalBanner.swift       # Level 5 persistent
│
├── Resources/
│   ├── Audio/
│   │   ├── gentle/
│   │   ├── nudge/
│   │   ├── aggressive/
│   │   ├── roast/
│   │   └── missed/
│   │
│   └── Assets.xcassets/
│
└── Tests/
    ├── ChiChaTests/
    └── ChiChaUITests/
```

---

## Development Phases

### Phase 1: Foundation & Data Layer ✅ COMPLETED

**Goal:** Rock-solid foundation — database, models, and core services

**Completed Deliverables:**

1. **Project Setup**
   - ✅ Configured app for menu bar + floating window capability
   - ✅ App entitlements (calendar access configured)
   - ✅ AppDelegate for lifecycle management

2. **Core Data Layer**
   - ✅ `MemoryEntity` - Full Core Data entity with all attributes
   - ✅ `PersistenceController` - Core Data stack management

3. **Core Models**
   - ✅ `MemoryCategory` - 5 categories with icons, priority weights, escalation rules
   - ✅ `RoastLevel` - 5 levels with time thresholds, notification types, volume multipliers
   - ✅ `ReminderStatus` - pending, reminded, snoozed, completed, missed
   - ✅ `MemorySource` - manual, screen_capture, chat
   - ✅ `RecurrencePattern` - daily, weekly, monthly, yearly
   - ✅ `Memory+Extensions` - Type-safe accessors and fetch request helpers

4. **Memory Service**
   - ✅ Full CRUD operations
   - ✅ Search functionality
   - ✅ Snooze support (1h, 2h, tomorrow, next week)
   - ✅ Recurring memory processing
   - ✅ Auto-cleanup (3-month retention)
   - ✅ Published counts for reactive UI

5. **Audio Manager**
   - ✅ Load and catalog audio files by roast level
   - ✅ Random selection within level
   - ✅ Playback with volume control
   - ✅ Queue management (no overlap)
   - ✅ Mute toggle

6. **Audio Folder Structure**
   ```
   Resources/Audio/
   ├── gentle/      # Level 1 - Whisper
   ├── nudge/       # Level 2 - Nudge
   ├── aggressive/  # Level 3 - Push
   ├── roast/       # Level 4 - Roast
   └── missed/      # Level 5 - Brutal
   ```

7. **Test UI**
   - ✅ ContentView with category filtering
   - ✅ Add/Edit/Delete memories
   - ✅ Audio playback testing
   - ✅ Settings view placeholder

### Phase 2: User Interface — Widget & Chat ✅ COMPLETED

**Goal:** Visual foundation — the always-visible widget and chat interface

**Completed Deliverables:**

1. **Menu Bar Presence**
   - ✅ Menu bar icon with dropdown menu
   - ✅ App stays running in background
   - ⏳ LSUIElement (needs manual Xcode config - see TODO_MANUAL_STEPS.md)

2. **Floating Widget**
   - ✅ `WidgetManager` - NSPanel-based floating window with KeyablePanel subclass
   - ✅ `WidgetView` - 72x72px rounded square widget (20px corner radius)
   - ✅ `WidgetState` - 5 states (idle, watching, pending, urgent, missed) with solid colors
   - ✅ Always-on-top (floating window level)
   - ✅ Draggable with position persistence (UserDefaults)
   - ✅ Spring animations and pulse effects for active states
   - ✅ Badge showing pending count

3. **Widget Context Menu**
   - ✅ Open Chat
   - ✅ Open Full App
   - ✅ Settings (with fallback window creation)
   - ✅ Debug: Set State (for testing)
   - ✅ Quit ChiCha

4. **Chat Panel (Premium UI)**
   - ✅ `ChatPanelView` - 380x520px slide-out panel with ultra-thin material background
   - ✅ `ChatMessage` - Message model
   - ✅ `ChatBubble` - Premium styled message bubbles with CHICHA avatar (rounded square)
   - ✅ Smart positioning (adjusts to screen edges)
   - ✅ Spring animations on open/close
   - ✅ Keyboard input working (KeyablePanel)

5. **Chat Components**
   - ✅ Header with rounded square branding avatar and close button (hover turns red)
   - ✅ Scrollable message list with auto-scroll and entry animations
   - ✅ Quick actions bar (Pending, Today, Add) with color-coded buttons
   - ✅ Premium input field with focus ring animation
   - ✅ Send button with hover glow effects
   - ✅ Basic NLP for common intents

6. **Full App Window (Premium UI)**
   - ✅ Beautiful sidebar with CHICHA branding
   - ✅ Color-coded category rows with selection animation
   - ✅ Stats section (Total, Pending, Overdue)
   - ✅ Audio test buttons
   - ✅ Detail header with category icon, search field, add button
   - ✅ Memory cards with status indicator, badges, action buttons
   - ✅ Delete button with confirmation dialog
   - ✅ Dividers between memories
   - ✅ Empty state views

7. **Settings Window**
   - ✅ General settings (launch at login, reset widget position)
   - ✅ Audio settings (volume, mute, test playback)
   - ✅ About tab with branding
   - ✅ Direct window creation fallback

8. **Keyboard Shortcuts**
   - ✅ Cmd + Shift + C to toggle chat
   - ✅ Menu bar shortcuts

9. **Consistent Design System**
   - ✅ 20px corner radius throughout (widget, chat, icons)
   - ✅ Rounded square icons instead of circles
   - ✅ Spring animations on interactions
   - ✅ Hover effects on buttons
   - ✅ Color-coded categories

**Files Created/Modified:**
```
UI/
├── Widget/
│   ├── WidgetState.swift      # Widget state enum with solid colors
│   ├── WidgetManager.swift    # Window management with KeyablePanel
│   └── WidgetView.swift       # Rounded square widget UI
├── Chat/
│   ├── ChatMessage.swift      # Message model
│   ├── ChatBubble.swift       # Premium message bubbles with avatar
│   └── ChatPanelView.swift    # Premium chat panel UI
└── Settings/
    └── SettingsView.swift     # Settings tabs

ContentView.swift              # Premium full app window UI
ChiChaApp.swift               # App delegate with window creation
```

---

### Phase 3: Intelligence Layer — NLP & Claude Integration ✅ COMPLETED

**Goal:** Make CHICHA understand and respond intelligently

**Completed Deliverables:**

1. **Claude API Service**
   - ✅ `KeychainService` - Secure storage for API key in macOS Keychain
   - ✅ `ClaudeService` - Full API client with async/await
   - ✅ `ClaudeModels` - Request/response models
   - ✅ Error handling with retry logic (3 retries)
   - ✅ Rate limiting awareness with exponential backoff

2. **Intent Classification System**
   - ✅ `ParsedIntent` enum with all intent types:
     - addMemory, queryMemory, listPending, markComplete
     - deleteMemory, snooze, whatsPending, whatsToday
     - suggest, greeting, unknown
   - ✅ `IntentParseResult` for JSON parsing from Claude
   - ✅ Prompt engineering for intent extraction with context

3. **NLP Router**
   - ✅ `NLPRouter` - Central routing for all user input
   - ✅ Quick local processing for common patterns
   - ✅ Claude-powered processing for complex inputs
   - ✅ Intent-specific handlers for each action type
   - ✅ Graceful error handling with sarcastic messages

4. **Response Generator**
   - ✅ Sarcastic personality system prompt
   - ✅ Context-aware responses (pending count, overdue, etc.)
   - ✅ Dynamic sarcasm based on user's history
   - ✅ Extra attention for girlfriend-related queries

5. **Memory Intelligence**
   - ✅ Auto-categorization via `categorizeMemory()`
   - ✅ Date/time extraction via `extractDateTime()`
   - ✅ Category inference from context (girlfriend, work, etc.)
   - ✅ Smart suggestions via `handleSuggest()`

6. **Chat Flow Integration**
   - ✅ Chat input wired to NLPRouter
   - ✅ Processing indicator while Claude responds
   - ✅ Quick local responses for common queries
   - ✅ Sarcastic error messages

7. **Settings UI**
   - ✅ AI Settings tab in Settings window
   - ✅ Secure API key input with show/hide toggle
   - ✅ Key validation (must start with "sk-")
   - ✅ Key status indicator (configured/not configured)
   - ✅ Link to Anthropic console

**Files Created:**
```
Core/Services/Claude/
├── KeychainService.swift    # Secure API key storage
├── ClaudeModels.swift       # Request/response models
├── ClaudeService.swift      # API client
└── NLPRouter.swift          # Intent routing
```

**Phase 3 Success Criteria:**
- ✅ "Remember to call mom tomorrow" creates correct memory
- ✅ "What did I promise this week?" returns relevant memories
- ✅ "Mark grocery shopping done" updates status
- ✅ Responses are sarcastic and contextual
- ✅ Categories auto-assigned correctly

---

### Phase 4: Screen Watching & Auto-Capture ✅ COMPLETED

**Goal:** CHICHA sees everything and captures important stuff

**Completed Deliverables:**

1. **Screen Capture Service**
   - ✅ `ScreenCaptureService` - Full screen capture implementation
   - ✅ Request screen recording permission with `CGRequestScreenCaptureAccess`
   - ✅ Capture using `CGDisplayCreateImage` for main display
   - ✅ Configurable capture interval (10-120 seconds, default 30)
   - ✅ Frame buffer management (max 5 frames in memory)
   - ✅ Active app and window title detection
   - ✅ Start/stop/pause/resume capture controls

2. **OCR Pipeline**
   - ✅ `OCRService` - Vision framework integration
   - ✅ VNRecognizeTextRequest with accurate recognition level
   - ✅ Text extraction with confidence threshold (0.5 default)
   - ✅ Bounding box tracking for each text observation
   - ✅ Language correction enabled
   - ✅ Processing queue for async operations
   - ✅ Pattern detection for dates and commitments

3. **Content Analysis**
   - ✅ `ContentAnalyzer` - Claude-powered text analysis
   - ✅ Local pattern detection (fallback when no API key)
   - ✅ Detection types: promise, deadline, meeting, reminder, task, commitment
   - ✅ Confidence scoring for all detections
   - ✅ Deduplication (same content within 5 minutes ignored)
   - ✅ Source tracking (app name, window title)
   - ✅ Auto-categorization based on content

4. **User Confirmation Flow**
   - ✅ `DetectionConfirmationView` - Premium floating confirmation UI
   - ✅ Detection cards with type icon and confidence indicator
   - ✅ Expandable view for editing content
   - ✅ Category picker for adjusting suggestion
   - ✅ Due date toggle with date picker
   - ✅ Confirm/Dismiss buttons with animations
   - ✅ Sequential processing of pending detections
   - ✅ Detection badge on widget

5. **App Blacklist**
   - ✅ Default blacklist (1Password, Keychain, Terminal, etc.)
   - ✅ Add/remove apps from blacklist
   - ✅ Blacklist persisted to UserDefaults
   - ✅ Running apps list with block buttons
   - ✅ Search/filter in blacklist UI

6. **Settings Additions**
   - ✅ Screen Watch tab in Settings
   - ✅ Permission status indicator with grant button
   - ✅ Screen watching toggle (enable/disable)
   - ✅ Capture interval slider (10-120 seconds)
   - ✅ Claude analysis toggle (when API key available)
   - ✅ App blacklist management with search
   - ✅ Pending detections section
   - ✅ Clear all detections option

7. **Widget Integration**
   - ✅ Detection indicator badge (orange eye icon with pulse)
   - ✅ Screen watching indicator (green border when active)
   - ✅ Context menu: Start/Stop Screen Watch
   - ✅ Services wired to ContentAnalyzer

**Files Created:**
```
Core/Services/ScreenWatch/
├── ScreenCaptureService.swift  # Screen capture with permission handling
├── OCRService.swift            # Vision framework OCR
└── ContentAnalyzer.swift       # Claude-powered content analysis

UI/Detection/
└── DetectionConfirmationView.swift  # Confirmation popup UI
```

**Phase 4 Success Criteria:**
- ✅ Screen captures happening at configurable interval
- ✅ OCR extracts text accurately with Vision framework
- ✅ Relevant content detected via pattern matching + Claude
- ✅ User can confirm/edit/dismiss detections
- ✅ Blacklisted apps ignored during capture
- ✅ Widget shows detection and capture status

---

## Required Permissions

- **Screen Recording** — For screen capture functionality
- **Accessibility** — For global hotkeys
- **Notifications** — For reminder delivery
- **Calendar** — For EventKit integration
- **Microphone** — Not needed (audio playback only)

---

## Dependencies

| Dependency | Purpose |
|------------|---------|
| SwiftUI | UI Framework |
| Core Data | Local persistence |
| Vision | OCR text extraction |
| AVFoundation | Audio playback |
| EventKit | Calendar integration |
| Claude API | LLM for NLP & context understanding |

---

*Document Version: 1.0*
*Last Updated: November 29, 2025*
