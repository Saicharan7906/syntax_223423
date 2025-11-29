# CHICHA - Manual Configuration Steps

These steps need to be done manually in Xcode.

---

## Phase 2: Menu Bar Agent Configuration

### Step 1: Make App Run as Menu Bar Agent (LSUIElement)

In Xcode:
1. Select the **ChiCha** project in the navigator
2. Select the **ChiCha** target
3. Go to the **Info** tab
4. Click **+** to add a new key
5. Add: `Application is agent (UIElement)` = `YES`
   - (Raw key: `LSUIElement`)

This makes the app:
- Not appear in the Dock
- Not have a menu bar when running
- Run as a background agent with just the floating widget

### Step 2: Enable Required Capabilities (if needed later)

For Screen Recording (Phase 3+):
1. Go to **Signing & Capabilities** tab
2. Click **+ Capability**
3. Add **Screen Recording** (requires special entitlement request from Apple for distribution)

---

## Notes

- After setting `LSUIElement = YES`, the app will only show the floating widget
- The main window from Phase 1 testing will no longer appear automatically
- Access Settings via right-click on widget → Settings

---

*Last Updated: Phase 2*
