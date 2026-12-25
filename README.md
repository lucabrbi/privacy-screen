<div align="center">

<img src="https://lucabrbi.github.io/privacy-screen/img/icon.png" width="104" alt="">

# Privacy Screen

**Two display effects for your Mac, and a straight answer about what they can’t do.**

[Website](https://lucabrbi.github.io/privacy-screen/) · [Build it](#build-and-run-it) · [What it cannot do](#what-it-cannot-do) · [Safety](#safety) · [Privacy](#privacy) · [Problems and answers](#problems-and-answers)

</div>

![A laptop whose screen is half readable and half covered in noise. Title: Privacy Screen.](https://lucabrbi.github.io/privacy-screen/img/poster-hero.jpg)

A small, native Mac app that lives in the menu bar. It lays a transparent layer over every connected display and offers two
effects that make the screen somewhat harder to read or to capture. You can use either one, or both together.

| | **Dither** | **Flicker** |
| --- | --- | --- |
| **What it is** | A fine, still pattern of gray cells | Noise in one refresh of the display that the next refresh cancels |
| **What you notice** | A little less contrast | A lot less contrast |
| **What it does** | Takes a few centimeters of reading distance away from someone further back | Covers screenshots of the whole screen with noise |
| **What it needs** | Any display | A display that runs at 120 Hz or more |
| **Is it flashing light?** | No | **Yes.** Read [Safety](#safety) first |

It uses no camera, does not watch what you type, sends nothing and saves nothing. It is written in Swift with SwiftUI, AppKit and
Metal, and uses nothing but Apple’s own frameworks.

> The panel in these pictures is drawn by the app’s own code, and the noise and the gray cells by its own shader. The laptop and
> the keys are 3D renderings, and the letter on the screen is made up.

## Contents

* [The pictures](#the-pictures)
* [What it cannot do](#what-it-cannot-do)
* [What you need](#what-you-need) and [how to build it](#build-and-run-it)
* [First use](#first-use), [Dither](#dither), [Flicker](#flicker)
* [Safety](#safety)
* [The shortcut and VoiceOver](#the-shortcut-and-voiceover)
* [Privacy](#privacy), and how it is enforced
* [How it works inside](#how-it-works-inside)
* [What has been tested, and what has not](#what-has-been-tested-and-what-has-not)
* [Memory and energy](#memory-and-energy)
* [Problems and answers](#problems-and-answers)
* [The source folders](#the-source-folders)

## The pictures

| | |
| --- | --- |
| ![Three squares: noise, the opposite noise, and readable numbers. Every refresh is noise. The next one cancels it.](https://lucabrbi.github.io/privacy-screen/img/poster-flicker.jpg) | ![Letters twelve times enlarged with a checkerboard of gray cells over them.](https://lucabrbi.github.io/privacy-screen/img/poster-dither.jpg) |
| **Flicker.** Two refreshes in a row, and what your eyes make of them. | **Dither.** The real cells, two pixels wide, over real letters. |
| ![The panel in light and dark. Two effects. One panel.](https://lucabrbi.github.io/privacy-screen/img/poster-panel.jpg) | ![The list of apps for an effect. Only where you need it.](https://lucabrbi.github.io/privacy-screen/img/poster-apps.jpg) |
| **The panel.** It opens from the menu bar. | **App lists.** Each effect can have its own. |
| ![The warning that appears before flicker starts. It asks before it flashes.](https://lucabrbi.github.io/privacy-screen/img/poster-safety.jpg) | ![Four keys: control, option, command and P. Everything off. At once.](https://lucabrbi.github.io/privacy-screen/img/poster-keys.jpg) |
| **The question.** Flicker never starts without it. | **The shortcut.** ⌃⌥⌘P, in every app. |
| ![Rules from the source code that deny the network and the disk. It locks itself out.](https://lucabrbi.github.io/privacy-screen/img/poster-lock.jpg) | ![A laptop seen from far to the side. The screen is still readable.](https://lucabrbi.github.io/privacy-screen/img/poster-side.jpg) |
| **The lock.** No network, no disk, enforced by macOS. | **The limit.** From the side, it still reads. |

## What it cannot do

![From the side, it still reads. No app can narrow a viewing angle.](https://lucabrbi.github.io/privacy-screen/img/poster-side.jpg)

Read this before you rely on it.

* **It cannot narrow the viewing angle.** Every pixel sends its light in the same directions, whatever an app draws.
  Only hardware can change that, such as a privacy filter that you put on the screen.
* **Dither is a marginal effect.** It does nothing against someone reading over your shoulder from close by, and hardly
  anything against a view from the side.
* **Flicker does not hide the screen from people.** That includes a quick glance: eyes average over roughly 50 to 100 ms,
  so any look longer than a few refreshes already sees the clean picture.
* **Flicker does not stop most cameras.** An ordinary phone photo often merges several exposures, and that can remove the
  noise. On the LCD of a MacBook, most photos should stay readable.
* **Noise in a screenshot can be removed.** It covers the picture but does not destroy it. In a test, simple arithmetic on one
  screenshot brought back nearly every word.
* **It does not stop other software on your Mac.** A program can capture a single window without the layer on top.

If something must stay private, turn the screen away, use a hardware filter, or do not open it in public.

**Flicker is flashing light.** Read [Safety](#safety) before you switch it on.

## What you need

* A Mac with Apple silicon (M1 or later). Intel Macs are not supported.
* macOS 14 or later.
* Xcode 15 or later, Apple's free tool for building apps. It takes about 5 GB once installed, and more space while it
  installs.
* For Flicker, a display that runs at 120 Hz or more. Dither works on any display.

The app was developed on one Mac: a 14-inch MacBook Pro with an M4 Pro and its built-in 120 Hz LCD, on macOS 15.7.3 with
Xcode 26.3. The code also handles OLED, external and 60 Hz displays, but those have not been tried.

## Build and run it

### 1. Install Xcode

Get Xcode from the App Store. If the App Store says that your macOS is too old for it, take an older version from
<https://developer.apple.com/download/all/>:

| Your macOS | An Xcode that runs on it |
| --- | --- |
| 26.6 or later | the one in the App Store |
| 15.6 or later | Xcode 26.3 |
| 14.5 or later | Xcode 16.2 |
| 14.0 or later | Xcode 15.4 |

A download from that page is a `.xip` file. Double-click it to unpack it, then move Xcode to your Applications folder.

Both places ask you to sign in with an Apple Account. A free one is enough. Building the app needs no account.

Open Xcode once, accept the license and let it finish installing.

### 2. Install the Metal compiler (Xcode 26 and later)

Metal is Apple's language for graphics. From Xcode 26 on, its compiler is a separate download of about 700 MB. Open the
Terminal app and enter:

```bash
xcodebuild -downloadComponent MetalToolchain
```

You can also get it in Xcode, under Xcode > Settings > Components. With Xcode 15 or 16, skip this step.

### 3. Build the app

Get the source. Either choose **Code > Download ZIP** at the top of this page and unpack it, or enter this in Terminal:

```bash
git clone https://github.com/lucabrbi/privacy-screen.git
```

Then use Xcode **or** Terminal.

**In Xcode**

1. Double-click `PrivacyScreen.xcodeproj`. If Xcode asks whether you trust the project, choose Trust and Open.
2. At the top of the window, make sure that the scheme is PrivacyScreen and the destination is My Mac.
3. Choose Product > Run, or press Command-R.

The app starts without a window and without a Dock icon. Look for its icon in the menu bar, a small outline of a display.

**In Terminal**

Go to the folder with the source:

```bash
cd privacy-screen
```

If Terminal does not find it, type `cd`, a space, then drag the folder onto the Terminal window and press Return. macOS may
ask whether Terminal may open files in that place. Allow it.

Build the app, then start it:

```bash
xcodebuild -project PrivacyScreen.xcodeproj -scheme PrivacyScreen -configuration Release -destination 'platform=macOS' -derivedDataPath build
open build/Build/Products/Release/PrivacyScreen.app
```

The build worked if it ends with `** BUILD SUCCEEDED **`.

### 4. Keep the app

| Built with | The app is here |
| --- | --- |
| Terminal | `build/Build/Products/Release/PrivacyScreen.app`, inside the project folder |
| Xcode | Choose Product > Show Build Folder in Finder, then open `Products/Debug` |

If the app is running, quit it first: click its icon, then **Quit Privacy Screen**. Two copies at once get in each other's way.

Copy it to your Applications folder in Finder, or in Terminal, from the project folder:

```bash
ditto build/Build/Products/Release/PrivacyScreen.app "/Applications/Privacy Screen.app"
open "/Applications/Privacy Screen.app"
```

To replace an older copy, quit the app, move the old copy to the Trash, and do the same again.

You can delete the `build` folder afterward.

### Signing

There is nothing to set up. The project uses "Sign to Run Locally", which needs no Apple account, no team and no paid
membership. An app signed this way is meant for the Mac that built it. To use it on another Mac, build it there.

## Run the tests

In Xcode, choose Product > Test, or press Command-U. Or in Terminal, from the project folder:

```bash
xcodebuild test -project PrivacyScreen.xcodeproj -scheme PrivacyScreen -destination 'platform=macOS' -derivedDataPath build
```

The last lines should include `** TEST SUCCEEDED **`. The tests check the calculations, the safety rules and the app's own
source code. They do not start the app and never show an effect on your screen.

## First use

1. Click the icon in the menu bar. The panel opens. Everything is off.
2. Switch on **Dither**. The pattern covers all your displays.
3. Move **Strength** until you can still read comfortably.
4. Stand where someone else might stand and look at your own screen. That tells you more than any number here.
5. Press **⌃⌥⌘P** (Control-Option-Command-P). Everything goes off at once. Press it again and it comes back as it was.

The button at the top of the panel does the same as the shortcut. It says **Turn everything off** or **Turn back on**. If you
have not used any effect since the app started, it says **Turn on dither** and does that.

The icon turns into a checkerboard while an effect is showing. It gets a warning sign if Flicker is on but cannot run on one
of your displays, or if the app cannot draw at all.

### Only in these apps

Each effect has its own switch **Only in these apps**. With it on, the effect shows only while one of the listed apps is in
front.

* **Add app** lists the apps that are running. To see another one, open it first.
* The effect still covers the whole screen, on every display, not only that app's windows.
* With an empty list the effect never shows. The panel tells you so.

## Dither

**What it does.** Half of the cells in a very fine pattern turn gray. Someone too far away to tell the cells apart sees the
picture mixed with gray, with less contrast. You lose the same average contrast yourself.

**How much it helps.** Very little. These numbers come from a simulation, not from tests with people. Text recognition
software stood in for a reader with 20/20 vision, with dark text on a light background on a MacBook Pro. They show how far
away 80% of the characters could still be read:

| Text size | No effect | Strength 70% (the default) | Strength 100% |
| --- | --- | --- | --- |
| 13 pt | 88 cm (35 in) | 84 cm (33 in) | 78 cm (31 in) |
| 20 pt | 130 cm (51 in) | 126 cm (50 in) | 118 cm (46 in) |

| Helps a little against | Does not help against |
| --- | --- |
| Someone further away: a few centimeters less reading distance | Someone close behind you |
| | Someone at the same distance, looking from the side |
| | A zoom lens, or anyone who steps a little closer |

**Advanced**

* **Pattern**: Checkerboard, Columns or Rows.
* **Frequency**: how fine the pattern looks from 50 cm (20 in), in cycles per degree of your sight. People with 20/20 vision
  can make out about 30. Lower means larger cells. They get in the way of reading more, for others and for you. Cells are
  whole pixels, so the panel shows what each display really gets. On a MacBook Pro the default comes out at 31.
* **Amplitude**: how solid the gray cells are at full strength.

## Flicker

![Every refresh is noise. The next one cancels it.](https://lucabrbi.github.io/privacy-screen/img/poster-flicker.jpg)

**What it does.** Every spot on the screen is pushed toward white in one refresh and toward black in the next, in a random
pattern. Averaged over the two, the pattern cancels and the picture stays, with less contrast. That costs you a lot: by
calculation, black text on white drops from 21:1 to about 2.5:1 on the LCD of a MacBook, 4.5:1 on a fast LCD and 5.8:1 on OLED.
Web guidelines ask for at least 4.5:1. Use a lower **Strength** if reading becomes hard.

| It covers with noise | It does not stop |
| --- | --- |
| A screenshot of the whole screen | A person looking at the screen, even for a moment |
| One frame of a recording of the whole screen | Several frames of a recording that are averaged |
| On OLED or a fast LCD, one camera exposure much shorter than 1/120 s | Most photos of a MacBook LCD |
| | An exposure of 1/60 s or longer |
| | A phone photo that merges several exposures |
| | A capture of a single window |

The exposure times are for a display at 120 Hz. Faster displays need shorter ones.

**Covered does not mean gone.** Large parts can still be readable, and simple arithmetic can restore the whole picture from a
single screenshot. Flicker helps against a casual look at a screenshot, not against someone who wants to know.

* **It affects your own captures too.** Your screenshots, recordings and calls in which you share the whole screen will have
  the noise. Switch Flicker off first.
* **The type of panel matters for photos.** LCDs like those in most MacBook Pros change slowly and blur the two refreshes
  together, so even a very short exposure keeps only an estimated 20 to 40% of the noise. OLED keeps nearly all of it.
  Screenshots keep all of it on every panel.
* **Panel type** is a guess, because macOS does not say what a display is. You can correct it under **Displays**:
  "Slow LCD (most MacBooks)", "Fast LCD" or "OLED". It decides how much noise Flicker adds.

**Advanced**

* **Noise amplitude**: how much noise full strength adds. More hides more, and leaves you less contrast. There is a limit, so
  that the picture never disappears.

### 60 Hz displays, Low Power Mode and pauses

Flicker runs only where it can alternate fast enough. The **Displays** section says for each display whether it can, and if
not, why.

* **60 Hz displays.** Flicker stays off there and the app shows a warning. You would see it flash. If your display can go
  faster, choose a higher Refresh Rate in System Settings > Displays. If no connected display is fast enough, you cannot switch
  Flicker on.
* **Low Power Mode.** It slows the built-in 120 Hz display down to 60 Hz, which would make Flicker dangerously slow. So the
  app keeps Flicker off there. You find that mode in System Settings > Battery.
* **Pauses.** A busy Mac skips some refreshes. Flicker puts up with about one in seven. If more are missed, the noise goes
  away, and Flicker pauses if that goes on. It comes back by itself once the Mac is less busy: it tries again after 3 seconds,
  and later at least every 24 seconds.

Dither has none of these limits.

## Safety

![It asks before it flashes. The warning that appears before flicker starts.](https://lucabrbi.github.io/privacy-screen/img/poster-safety.jpg)

* **Seizures.** The alternation is 60 Hz or faster, and can drop to about 50 Hz while the Mac is busy. That is
  above the rates that usually trigger photosensitive seizures, but some people can react even at 60 Hz. If you or anyone who can see your screen has had a seizure or is sensitive to flashing light, do not use Flicker.
* **Eye strain and headaches.** Flicker can cause both, even if the picture looks steady to you. If you feel unwell, press
  ⌃⌥⌘P and leave it off.
* **Missed refreshes.** When the Mac is busy, the alternation can become slower and more visible for a moment. If too many
  refreshes are missed in a short time, the app leaves the noise out for a second or longer. If that goes on, it pauses Flicker
  and says so. While the noise is out, Flicker hides nothing.
* **It can start again by itself.** While Flicker is on, it also starts on any 120 Hz display you connect. It comes back after
  sleep and after a pause.
* **Breaks.** After every 20 minutes of Flicker a short note suggests a break.
* **OLED MacBook Pros** already flicker at 240 Hz by themselves below full brightness. Flicker comes on top of that.
* **Dim flashing lights.** This macOS setting does not dim Flicker. If you have it on, the app says so before Flicker starts.
  If you turn it on later, Flicker goes off. The setting is in System Settings > Accessibility > Display, or
  Accessibility > Motion on macOS 26 and later.

The app asks you to confirm the first time you switch on Flicker after each start. It begins only when you choose
**Switch flicker on**.

## The shortcut and VoiceOver

⌃⌥⌘P works in every app. macOS tells Privacy Screen about these keys only, not about anything else you type. The panel shows
the shortcut next to the main button if macOS accepted it. Another app may use the same keys, and then both react.

**If you use VoiceOver:** Control-Option-Command-P is also its command for finding the next plain text, so the two clash. Use
the button at the top of the panel instead. Or open VoiceOver Utility > General and make Caps Lock the only VoiceOver
modifier.

## If you cannot find the icon

macOS hides menu-bar icons when there is no room, for example next to the notch. **Open the app again** while it is running, in
Finder or with Spotlight. The same panel then appears in a window. In Terminal, if the app is in Applications:

```bash
open "/Applications/Privacy Screen.app"
```

* On macOS 26 and later, see whether the app is allowed in System Settings > Menu Bar.
* Quit other menu-bar apps to make room.

## Quit and force quit

* **Quit:** click **Quit Privacy Screen** at the bottom of the panel. The effects end with the app.
* **Force quit:** if the app does not react, enter this in Terminal:

  ```bash
  pkill -x PrivacyScreen
  ```

  If it is still there after a few seconds, use `pkill -9 -x PrivacyScreen`.
* **Without Terminal:** open Activity Monitor, search for "Privacy", select the app, click the stop button (X) and choose
  Force Quit.

The usual Force Quit window (Option-Command-Escape) may not list the app, because it has no Dock icon.

## Settings are forgotten on purpose

Nothing is saved, not even your preferences. Every start begins with both effects off and the default values. Your app lists and
panel types are gone as well.

## Privacy

**What the app does**

* It sends nothing over any network and writes nothing to disk. There is no telemetry, no analytics and no update check.
* It does not use the camera, the microphone, screen recording, input monitoring or accessibility control. macOS should never
  show a permission request from it.
* While it runs, it knows which apps are running, which one is in front and which displays are connected. That stays in
  memory.
* It only draws on top. It never reads what is on your screen.

![It locks itself out. Rules that deny the network, files, camera, microphone and other programs.](https://lucabrbi.github.io/privacy-screen/img/poster-lock.jpg)

**How that is enforced**

* Before anything else, the app asks macOS to block its own access to the network and to writing files. It cannot undo that
  while it runs.
* It then tries to open a connection, only to this Mac itself, and to create a file. If either one works, it shows an error and quits.
* The tests search the source code for forbidden functions. The list is in `PrivacyScreenTests/PrivacyRules.swift`.

**What macOS still records**

macOS keeps its usual records about every app, and no app can prevent that. They include when an app was started, which apps
have menu-bar icons, crash reports and the system log. If you share
analytics with Apple, macOS may send some of these records. It may also move the memory of any app to its swap file on disk.

Building the app is a different matter. Xcode writes files and logs of its own and uses the network for its downloads.

## How it works inside

```mermaid
flowchart TD
    main["main.swift<br>engages the lock before anything else"] --> lock["RuntimeLock and SandboxLock.c<br>no network, no files, checked by trying"]
    main --> app["AppDelegate<br>menu-bar icon, panel, shortcut"]
    app --> model["ShieldModel<br>settings, kept in memory only"]
    panel["SwiftUI panel"] <--> model
    front["FrontmostAppMonitor<br>which app is in front"] --> model
    model --> coordinator["OverlayCoordinator<br>works everything out anew after each change"]
    coordinator --> recipe["OverlayRecipe<br>what one display should show"]
    recipe --> overlay["One overlay per display<br>transparent window, own render thread"]
    overlay --> shader["Shaders.metal<br>gray cells and noise"]
    overlay --> tally["FrameTally<br>leaves the noise out within a few frames"]
    tally --> guard["CadenceGuard<br>pauses flicker, tries again later"]
    guard --> coordinator
```

**The noise cancels exactly.** Every spot has a random but fixed starting color, black or white. The second frame of a pair is
always the opposite of the first. Over a pair each spot shows the same two values and only the order differs, so nothing of the
pattern is left on average. That holds whatever the gamma of the display, and only because there are two levels of noise.

**Frames are counted, never timed.** The app does not work out from a clock which half comes next. After a missed refresh that
could show the same half several times in a row, and you would see a flash.

**Every frame has an appointment.** The app tells macOS for which refresh a frame is meant. Without that, frames collided now
and then: in a test on a MacBook Pro, only 85 to 115 of 120 refreshes a second got one. Once each frame had its time, 119 to
120 did, except while another program kept the graphics chip very busy.

**The glass has the last word.** Metal reports when each frame really reached the display. Three late frames in a row, or more
than 15% missed over about a second, and the noise is left out from the next pair on. If that lasts, flicker pauses. It tries
again after 3 seconds, then less often, and the noise returns only after a steady second.

**An overlay never holds an old frame.** A frozen frame of noise would be worse than none. The window turns invisible whenever
the display sleeps, the screen locks or Metal has no frame to offer.

**LCDs stay balanced.** An LCD reverses its voltage on every refresh. Cells that always start with white would leave a ghost
image behind, so each cell swaps its order every few seconds, at its own moment.

The reasons for all numbers are next to them in [`Tuning.swift`](PrivacyScreen/Core/Tuning.swift).

## What has been tested, and what has not

| Tested | How |
| --- | --- |
| Calculations, safety rules, settings, forbidden functions in the source | 141 automated tests |
| The network and disk lock | 28 attempts to get around it, all refused |
| The two halves of the noise cancel | On the graphics chip, pixel by pixel, in 8-bit color |
| Displays that connect, disconnect, change speed or get stuck | With simulated displays |
| Flicker on a display that drops to 60 Hz | Simulated: the last noise was shown 0.13 seconds after the drop |

| Not tested | |
| --- | --- |
| Real cameras and phones | Everything about photos here is calculated |
| External, OLED and 60 Hz displays | The code handles them, but none was connected |
| Other Macs, and macOS other than 15.7.3 | Developed on one 14-inch MacBook Pro with M4 Pro |
| Eye strain, and reading distances with people | The distances come from a simulation |
| VoiceOver in daily use | The labels are there |

If you try one of these, an [issue](https://github.com/lucabrbi/privacy-screen/issues) with what you saw is welcome.

## Memory and energy

* **Memory.** On a 14-inch MacBook Pro, the app took about 25 MB with everything off, 100 MB with Dither, 120 MB with Flicker
  and 190 MB with both. Larger displays need more, and so does every further display.
* **Dither** is a still picture. It is drawn once, and again every two minutes so that all pixels age alike.
* **Flicker** draws at every refresh, so the display cannot slow down to save energy. On a 14-inch MacBook Pro with M4 Pro it
  took about 6% of one processor core, or 13% together with Dither. A full-size frame took about 0.1 ms of graphics time, out of
  the 8.3 ms between two refreshes. The effect on battery life has not been measured.

## Problems and answers

**The build stops with an error about a missing Metal Toolchain.**
Do [step 2](#2-install-the-metal-compiler-xcode-26-and-later), then build again.

**Terminal says "tool 'xcodebuild' requires Xcode".**
Terminal is using a smaller set of Apple's tools. Point it to Xcode, which asks for your Mac password:

```bash
sudo xcode-select -s /Applications/Xcode.app/Contents/Developer
```

**Xcode complains about signing.**
Select the project, then the target PrivacyScreen, then Signing & Capabilities. Set Team to None and Signing Certificate to
Sign to Run Locally. Do not add App Sandbox: the app has a stricter lock of its own, and the two do not work together.

**The app says "Privacy Screen cannot run safely" and quits.**
macOS did not accept the lock that blocks the network and the disk. The app never runs without it. The message gives the reason.

**An effect is on, but I see nothing.**
Read the line at the top of the panel. If it says "Switched on, but not showing now.", check **Only in these apps**, and for
Flicker the **Displays** section.

**I cannot switch on Flicker.**
No connected display can run it right now. The panel says why, usually 60 Hz or Low Power Mode.

**Flicker keeps pausing.**
The Mac is too busy to show every refresh in time. Flicker comes back by itself when that is over. Quitting demanding apps
helps, above all games, video exports and 3D programs.

**I see noise for an instant when I look around the screen.**
That is normal with Flicker. While your eyes sweep across the screen, they do not average the two refreshes in one spot.

**I see bands or stripes with Dither.**
This can happen when macOS scales the picture. Choose the default resolution in System Settings > Displays, or lower
**Frequency** a little.

**My screenshots are full of noise.**
That is Flicker doing its job. Press ⌃⌥⌘P, take the screenshot, then press it again.

**A macOS dialog that asks for permission seems to ignore my clicks.**
Press ⌃⌥⌘P, answer the dialog, then turn the effect back on. Whether the app can cause this has not been tested.

**A game is not covered.**
Some full-screen games take over the display. The app may not be able to draw on top of them.

**How do I remove the app?**
Quit it, then move `PrivacyScreen.app` and the project folder to the Trash. If you built it in Xcode, also delete the folder whose
name starts with `PrivacyScreen-` in `~/Library/Developer/Xcode/DerivedData`.

## The source folders

| Folder | What is in it |
| --- | --- |
| `PrivacyScreen/App` | Start, menu-bar icon, shortcut, the app in front, and the lock on network and disk |
| `PrivacyScreen/Core` | Settings, calculations and safety rules. `Tuning.swift` holds the default values, each with its reason |
| `PrivacyScreen/Overlay` | The transparent windows, one per display, and what is drawn in them. The patterns are in `Shaders.metal` |
| `PrivacyScreen/UI` | The panel |
| `PrivacyScreen/Resources` | The app icon, the accent color and the app's Info.plist |
| `PrivacyScreenTests` | The tests |
| `PrivacyScreen.xcodeproj` | The Xcode project |
| `docs` | The website and the pictures |

## License

No license has been chosen yet, so the usual copyright applies: you may read the source here, but not reuse it without asking.
