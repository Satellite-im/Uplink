# Performance

> See what the app is using, in a row at the top, and copy a log of it.

Performance shows what Uplink itself is using, in a small row across the top of the window: how much of the processor, how much memory, how many frames it's drawing, and how many spikes there have been. It keeps a log you can copy and send, which is the quickest way to tell us what the app was doing when it felt slow or used up a battery.

**Add it:** **Settings › Plugins › Discover › Performance › Add**. Remove it there when you're done: it's a tool for looking into the app, not something to leave on.

## The row

It sits under the title bar on a computer and under the status bar on a phone, above everything else.

| It says | Meaning |
| --- | --- |
| **CPU 4%** | How much of one processor core the whole app used over the last two seconds. More than 100% is more than one core at once. A dash where the device doesn't say. |
| **212 MB** | The memory the app holds. |
| **60 fps** | How many frames it drew each second. Nothing changing on the screen is 0, as it should be. |
| **2 spikes** | How many times something stood out since you added it. |
| The little graph | The processor over the last three minutes. A spike is red. |

## What counts as a spike

- The processor at half a core or more. A busy stretch is one spike, and the log says how long it lasted.
- A frame that took a tenth of a second or more to draw.
- The app held up for three tenths of a second or more: the window stopped answering for that long.

## The log

Press **Log** to read it, or **Copy** to put it on the clipboard. It has a line for each spike and one a minute saying what that minute came to. On Android and Linux the minute's line names the busiest parts of the app.

It keeps reading while the app is put away, more slowly, and marks those minutes **Put away**. So to find out what the app does to a phone's battery: add Performance, use the phone as you would for an hour, then open the app and copy the log.

The log is kept on your device, holds the last 500 lines, and is gone when the app closes. Nothing is sent anywhere unless you copy it and send it yourself.

## Where it says less

Windows and the browser don't tell an app how much of the processor it uses. There the row shows memory, frames and hold-ups, and a dash for the processor.

---

This page on the web: https://uplinkmessenger.com/docs/performance/
