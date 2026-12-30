# Wireframe result: Wide Mac widget, connected (4 screens)

Screens: 1. Now | 2. Option A: like the Live Activity | 3. Option B: timer in status line | 4. Option C: big timer, under name

## Chosen screen

The user picked screen 3: Option B: timer in status line. Implement only this one, not the other options. The pick beats any answer that disagrees; a note may still ask to borrow a detail from another screen.

## Answers to general questions (all screens)

- Q: Which one?
  A: (no answer, use your best judgment and say what you assumed)

---

# Screen 1 of 4: Now (reference, not a choice)

Frame 338x158 px. Coordinates are px from the frame's top-left. Treat this as layout intent (order, rows, nesting, relative size), not pixel-exact.

## Intended layout (top to bottom)

- [heading] "Studio" at 16,18 size 125x28  (ref: MacsWidgetView name)
- (row, left to right)
  - [button] "Disconnect" at 16,110 size 125x32  (ref: WidgetActionLabel)
  - [text] "12:34" at 18,78 size 90x26  (ref: session clock)
  - [image] "MacBook" at 151,39 size 171x103  (ref: MacsWidgetView figure)

## Changes from the original

None.

---

# Screen 2 of 4: Option A: like the Live Activity (not chosen, do not implement)

Frame 338x158 px. Coordinates are px from the frame's top-left. Treat this as layout intent (order, rows, nesting, relative size), not pixel-exact.

## Intended layout (top to bottom)

- [heading] "Studio" at 16,18 size 125x28  (ref: MacsWidgetView name)
- (row, left to right)
  - [text] "Connected via LAN" at 16,48 size 132x18  (ref: status line)
  - [button] "End  12:34" at 16,110 size 104x32  (ref: WidgetActionLabel)
  - [image] "MacBook" at 151,39 size 171x103  (ref: MacsWidgetView figure)

## Changes from the original

None.

---

# Screen 3 of 4: Option B: timer in status line (CHOSEN)

Frame 338x158 px. Coordinates are px from the frame's top-left. Treat this as layout intent (order, rows, nesting, relative size), not pixel-exact.

## Intended layout (top to bottom)

- [heading] "Studio" at 16,18 size 125x28  (ref: MacsWidgetView name)
- (row, left to right)
  - [text] "LAN · 12:34" at 16,48 size 132x18  (ref: status line)
  - [button] "Disconnect" at 16,110 size 104x32  (ref: WidgetActionLabel)
  - [image] "MacBook" at 151,39 size 171x103  (ref: MacsWidgetView figure)

## Changes from the original

None.

---

# Screen 4 of 4: Option C: big timer, under name (not chosen, do not implement)

Frame 338x158 px. Coordinates are px from the frame's top-left. Treat this as layout intent (order, rows, nesting, relative size), not pixel-exact.

## Intended layout (top to bottom)

- [heading] "Studio" at 16,18 size 125x28  (ref: MacsWidgetView name)
- (row, left to right)
  - [text] "12:34" at 16,50 size 90x26  (ref: session clock)
  - [button] "Disconnect" at 16,110 size 104x32  (ref: WidgetActionLabel)
  - [image] "MacBook" at 151,39 size 171x103  (ref: MacsWidgetView figure)

## Changes from the original

None.

