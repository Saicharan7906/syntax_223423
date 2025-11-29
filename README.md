# CHICHA - Your Sarcastic AI Memory Assistant

CHICHA is a macOS desktop application that remembers everything you forget - with a personality. It's your personal AI assistant that stores memories, schedules reminders, and roasts you when you ignore them.

## What is CHICHA?

CHICHA (short for "ChiCha" - like a friendly nickname) is designed to be the external memory you've always needed. Whether it's your girlfriend's birthday, a work deadline, or where you stored that important password - CHICHA remembers it all and makes sure YOU remember too.

## How It Works - The CHICHA Flow

```
┌─────────────────────────────────────────────────────────────────────────────┐
│                           CHICHA WORKFLOW                                    │
└─────────────────────────────────────────────────────────────────────────────┘

                              ┌──────────────┐
                              │   YOU TELL   │
                              │    CHICHA    │
                              └──────┬───────┘
                                     │
                    ┌────────────────┼────────────────┐
                    ▼                ▼                ▼
            ┌──────────────┐ ┌──────────────┐ ┌──────────────┐
            │    CHAT      │ │   SCREEN     │ │   CALENDAR   │
            │   INPUT      │ │   CAPTURE    │ │    SYNC      │
            │  "Remind me  │ │  Auto-detect │ │  Two-way     │
            │   to..."     │ │  promises    │ │  integration │
            └──────┬───────┘ └──────┬───────┘ └──────┬───────┘
                   │                │                │
                   └────────────────┼────────────────┘
                                    ▼
                         ┌─────────────────────┐
                         │   AI PROCESSING     │
                         │   (Claude API)      │
                         │                     │
                         │  • Parse content    │
                         │  • Extract dates    │
                         │  • Categorize       │
                         │  • Detect urgency   │
                         └──────────┬──────────┘
                                    │
                                    ▼
                         ┌─────────────────────┐
                         │   MEMORY STORAGE    │
                         │   (Core Data)       │
                         │                     │
                         │  • Content          │
                         │  • Category         │
                         │  • Due Date/Time    │
                         │  • Context          │
                         └──────────┬──────────┘
                                    │
               ┌────────────────────┼────────────────────┐
               ▼                    ▼                    ▼
      ┌────────────────┐  ┌────────────────┐  ┌────────────────┐
      │   PERMANENT    │  │  SCHEDULED     │  │   QUICK        │
      │   STORAGE      │  │  REMINDER      │  │   RECALL       │
      │                │  │                │  │                │
      │  Passwords,    │  │  With due      │  │  "What's       │
      │  Info, etc.    │  │  date/time     │  │  Sarah's       │
      │                │  │                │  │  favorite?"    │
      └────────────────┘  └───────┬────────┘  └────────────────┘
                                  │
                                  ▼
                    ┌─────────────────────────┐
                    │   ESCALATION ENGINE     │
                    │                         │
                    │   Time remaining:       │
                    │   ─────────────────     │
                    │   >30 min  → Whisper    │
                    │   15-30min → Nudge      │
                    │   5-15 min → Push       │
                    │   ≤5 min   → Roast      │
                    │   Missed   → Brutal     │
                    └───────────┬─────────────┘
                                │
           ┌────────────────────┼────────────────────┐
           ▼                    ▼                    ▼
   ┌──────────────┐    ┌──────────────┐    ┌──────────────┐
   │   WHISPER    │    │    NUDGE     │    │    PUSH      │
   │   Level 1    │    │   Level 2    │    │   Level 3    │
   │              │    │              │    │              │
   │  Gentle      │    │  Concerned   │    │  Urgent      │
   │  reminder    │───▶│  follow-up   │───▶│  warning     │
   │  🔔          │    │  🔔⚠️        │    │  ⚠️          │
   └──────────────┘    └──────────────┘    └──────┬───────┘
                                                  │
                              ┌────────────────────┘
                              ▼
           ┌──────────────────────────────────────┐
           │              ROAST                    │
           │             Level 4                   │
           │                                       │
           │  "Oh, so we're just IGNORING         │
           │   important things now?"              │
           │                                       │
           │  🔥 Full popup + Voice + Sass 🔥     │
           └─────────────────┬────────────────────┘
                             │
                             ▼
           ┌──────────────────────────────────────┐
           │              BRUTAL                   │
           │             Level 5                   │
           │                                       │
           │  "Congratulations. You've           │
           │   disappointed everyone."            │
           │                                       │
           │  💀 Maximum judgment mode 💀         │
           └─────────────────┬────────────────────┘
                             │
         ┌───────────────────┼───────────────────┐
         ▼                   ▼                   ▼
  ┌─────────────┐    ┌─────────────┐    ┌─────────────┐
  │  COMPLETE   │    │   SNOOZE    │    │   DISMISS   │
  │     ✓       │    │   10 min    │    │     ✗       │
  │             │    │     ↻       │    │             │
  │  Well done! │    │  (Loops     │    │  Ignored    │
  │  Proud of   │    │   back up)  │    │  (judged)   │
  │  you!       │    │             │    │             │
  └─────────────┘    └─────────────┘    └─────────────┘
```

### The Escalation Journey

```
TIME REMAINING          LEVEL           TONE              ACTION
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
     >30 min     →     WHISPER    →   Friendly      →   Gentle ping
    15-30 min    →      NUDGE     →   Concerned     →   Subtle popup
     5-15 min    →      PUSH      →   Urgent        →   Prominent alert
      ≤5 min     →      ROAST     →   Sarcastic     →   Full takeover
     MISSED      →     BRUTAL     →   Savage        →   Maximum guilt
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

* Girlfriend stuff escalates ONE LEVEL FASTER (because priorities!)
```

### Key Features

#### Memory Storage
- **Natural Language Input**: Just tell CHICHA what to remember in plain English
- **Smart Categorization**: Automatically categorizes memories into:
  - Girlfriend Stuff (escalates faster!)
  - Work Meetings
  - Promises You Made
  - Important Dates
  - Random Misc
- **Context Preservation**: Stores additional context with each memory
- **Permanent Memories**: Mark important items as permanent to prevent auto-cleanup

#### Intelligent Reminders
- **5-Level Escalation System**:
  - **Whisper** (>30 min) - Gentle, friendly reminder
  - **Nudge** (15-30 min) - Slightly concerned
  - **Push** (5-15 min) - Urgent, firm
  - **Roast** (≤5 min) - Aggressive, sarcastic
  - **Brutal** (Missed) - Disappointed, savage
- **Voice Reminders**: Custom audio clips that match the urgency level
- **Visual Alerts**: Full-screen popup alerts with level-appropriate styling
- **Smart Snoozing**: 10-minute snooze with automatic rescheduling

#### Screen Watching (Auto-Capture)
- **Automatic Promise Detection**: CHICHA watches your screen and detects when you make promises
- **Smart Analysis**: Uses AI to identify commitments in messages, emails, and chats
- **Privacy Controls**: Blacklist sensitive apps from being captured
- **Configurable Intervals**: Set how often the screen is analyzed

#### Calendar Integration
- **Automatic Event Creation**: Memories with due dates sync to your macOS Calendar
- **Two-Way Sync**: Updates and deletions are reflected in both places
- **Calendar Selection**: Choose which calendar to use for CHICHA events

#### Desktop Widget
- **Always Accessible**: Floating widget stays on your desktop
- **Quick Chat**: Click to open the chat panel instantly
- **Status Indicators**: See pending reminders at a glance

## What Can You Store?

CHICHA is designed to remember anything your brain tends to forget:

### Personal Information
- Passwords and PINs (stored securely)
- Account numbers
- Important codes and keys
- WiFi passwords for different locations

### Relationships
- Partner's preferences and sizes
- Anniversary and birthday dates
- Gift ideas
- Things they mentioned wanting
- Restaurant reservations

### Work & Professional
- Meeting times and agendas
- Project deadlines
- Client preferences
- Follow-up tasks
- Promise made to colleagues

### Daily Life
- Where you parked your car
- Locker combinations
- Subscription renewal dates
- Warranty expiration dates
- Medical appointment details

### Website & Online Content
- Article summaries to read later
- Product links you want to buy
- Recipe URLs
- Tutorial bookmarks
- Reference material

### Random But Important
- That movie someone recommended
- The name of that song you heard
- Ideas that came to you at 3 AM
- Things to tell someone next time you see them

## Installation

1. Clone or download the repository
2. Open `ChiCha.xcodeproj` in Xcode
3. Build and run the project
4. Grant necessary permissions:
   - Notifications (for reminders)
   - Screen Recording (for auto-capture)
   - Calendar (for event sync)

## Configuration

### API Key Setup
1. Get a Claude API key from [console.anthropic.com](https://console.anthropic.com)
2. Open Settings → AI
3. Enter your API key

### Voice Reminders
1. Add audio files to the Resources/Audio folder:
   - `gentle/` - Calm, friendly clips
   - `nudge/` - Slightly urgent clips
   - `aggressive/` - Urgent clips
   - `roast/` - Sarcastic clips
   - `missed/` - Disappointed clips
2. Supported formats: MP3, M4A, WAV

### Privacy Settings
- Open Settings → Screen Watch
- Add sensitive apps to the blacklist
- Adjust capture interval as needed

## Usage Examples

### Adding Memories via Chat

```
"Remember that Sarah's favorite flowers are sunflowers"

"Remind me to call mom on Sunday at 5pm"

"My Netflix password is MySecretPass123"

"I promised John I'd review his code by Friday"

"Remember the WiFi password at the coffee shop is CafeGuest2024"
```

### Quick Commands

- Click the floating widget to open chat
- Type naturally - CHICHA understands context
- Use categories for better organization
- Set due dates for time-sensitive items

## Suggested Features (Coming Soon)

We're always looking to improve CHICHA. Here are some features on our roadmap:

### Planned Features
- [ ] **iCloud Sync** - Access memories across all your devices
- [ ] **Encrypted Storage** - Enhanced security for sensitive data
- [ ] **Smart Suggestions** - AI-powered reminder time suggestions
- [ ] **Location-Based Reminders** - Trigger reminders when you arrive/leave places
- [ ] **Recurring Reminders** - Weekly, monthly, yearly repeat options
- [ ] **Tags & Search** - Better organization and findability
- [ ] **Export/Import** - Backup and restore your memories
- [ ] **Shortcuts Integration** - Siri and Shortcuts app support
- [ ] **Menu Bar Mode** - Minimal mode for quick access
- [ ] **Dark/Light Themes** - Match your system appearance

### Community Requested
- [ ] **Shared Memories** - Share specific memories with others
- [ ] **Templates** - Pre-made memory templates for common use cases
- [ ] **Statistics** - See your memory and completion trends
- [ ] **Custom Categories** - Create your own category types
- [ ] **Priority Levels** - Manual priority override
- [ ] **Attachments** - Add images or files to memories
- [ ] **Web Clipper** - Browser extension to save content directly

## Privacy & Security

- All data is stored locally on your Mac
- API keys are stored in the macOS Keychain
- Screen captures are processed locally and not stored
- Blacklist apps to prevent capture of sensitive content
- Calendar sync is optional and user-controlled

## Technical Details

- **Platform**: macOS 13.0+
- **Language**: Swift 5.9
- **UI Framework**: SwiftUI
- **Data Storage**: Core Data
- **AI Integration**: Claude API (Anthropic)
- **Audio**: AVFoundation
- **Calendar**: EventKit
- **Notifications**: UserNotifications

## Troubleshooting

### Notifications Not Working
1. Check System Preferences → Notifications → CHICHA
2. Ensure "Allow Notifications" is enabled
3. Check Settings → Reminders for permission status

### Audio Not Playing
1. Check Settings → Reminders → Voice Reminders is enabled
2. Verify audio files exist in Resources/Audio
3. Check volume and mute settings

### Calendar Not Syncing
1. Grant calendar permission in Settings → Calendar
2. If denied, open System Preferences → Privacy → Calendars
3. Enable "Auto-create calendar events" toggle

### Screen Capture Not Working
1. Grant Screen Recording permission when prompted
2. If denied, go to System Preferences → Privacy → Screen Recording
3. Add CHICHA to the allowed apps

## Contributing

Contributions are welcome! Feel free to:
- Report bugs
- Suggest new features
- Submit pull requests
- Improve documentation

## License

This project is for personal use. Contact the bunny@syntaxsarcasm.world for licensing inquiries.

## Credits

Created with care by SyntaxSarcasm

---

**Remember**: CHICHA remembers so you don't have to. But it will definitely judge you for forgetting.
