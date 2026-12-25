<a name="inspiration"></a>

> **Non-commercial use only**
>
> You’re welcome to enjoy, study and discuss this project for non-commercial purposes. The embedded fonts remain under their original license.
>
> The Christmas tree was inspired by [《和GPT一起把圣诞节装进了（ ）》](https://www.xiaohongshu.com/discovery/item/6b292652000000000f02bad1?source=webshare&xhsshare=pc_web&xsec_token=ABni5z_wxkpg8qeY3OiYUqA37PHGx0fzZB0C-BLFtVKP4=&xsec_source=pc_share), a Xiaohongshu post by **off-key💥(没流量版)**. Thank you for the inspiration! Xiaohongshu may ask you to sign in to view the post.
>
> The fidget spinner brand featured in these wallpapers is **[LAUTIE (老铁匠)](https://lautie.com/)**.

<h1 align="center">The Present · 当下即礼物</h1>

<p align="center"><strong>I reran the universe. Still you.</strong></p>
<p align="center">Three interactive Mac wallpapers. A Christmas tree written in code, a firework that finishes your sentence, and two stars that always find each other.</p>

<p align="center">
  <a href="https://stayaccept.github.io/the-present/"><strong>▶ Play in your browser</strong></a>　·　
  <a href="https://github.com/Stayaccept/the-present/releases/latest"><strong>Download for Mac</strong></a>　·　
  <a href="README.md">简体中文</a>
</p>

[![A tree lights up line by line, fireworks bloom and stardust traces a heart. Click to play.](docs/showcase.webp)](https://stayaccept.github.io/the-present/)

Try [Two Stars](https://stayaccept.github.io/the-present/#valentine) twice. Let the arrow finish writing, then tap the arrowhead to start over. The stars take different paths on every run. Watch where they meet.

On your desktop, the opening plays once. Hours later, when you close your windows, the snow is still falling and the heart is still beating.

## Seven little fidget spinners

![Close-up of the spinners on a branch, inside a firework and in orbit.](docs/edc.webp)

EDC stands for **everyday carry**. The little spinners you might keep in a pocket have found a home on your desktop. Three hang from the tree, two sit inside the smaller fireworks, and two ride the star rings.

Tap to give one a spin. Tap again to speed it up, or set both sides spinning at once. They slow down on their own. To hide all seven and their click targets, turn off **显示 EDC** in the 🎁 menu. The app remembers your choice.

## Christmas · A tree made of code

> I let time.spin(); Tonight, I set γ = 0 so the present is its own reward.

[![A Christmas tree drawn with brackets and code. Click to try it.](docs/lights.webp)](https://stayaccept.github.io/the-present/#lights)

In reinforcement learning, γ controls how much future rewards count. Set it to zero and only the immediate reward remains. That's where the title comes from. *The present* is both a moment and a gift.

Each line lights up at the middle, then recursively lights the two halves. Once the snow starts, tap **γ = 0**. A warm light reads back `0`, `present`, and `reward`, right down to the last dot.

## Lunar New Year · Fireworks

> All year, I predict() the next token. Tonight, the sky finishes my sentence.

[![Eight rays of text form a firework in a vermilion sky. Click to try it.](docs/fireworks.webp)](https://stayaccept.github.io/the-present/#fireworks)

A language model writes by predicting one small piece of text at a time. For one night, the sky gets the last token.

Read each pair of rays from left to right, starting at the top. Follow the spark that leaves **the sky**. It becomes the period after **my sentence**, turning the whole sky red. Tap the centre to set off another firework without losing the words.

## Valentine’s Day · Two stars

> I reran the universe. Still you.

[![A golden arrow writes a love note through a heart of stardust. Click to try it.](docs/valentine.webp)](https://stayaccept.github.io/the-present/#valentine)

When an experiment gives you a result you care about, you try another random seed. This time the experiment is the universe.

The arrow pauses before writing `Still you.` On every run, the two stars meet at the period after **you**. Tap the heart to light it up again, or the arrowhead for a fresh run.

## Pause, then tap a greeting

| Greeting | What to look for |
| --- | --- |
| Merry Christmas | A snowflake lands on the dot of the `i` in Christmas. |
| Happy New Year | A spark slips out of the space between New and Year and bursts into gold. |
| Happy Valentine's Day | Two stars meet at the apostrophe, form a tiny heart and give the big one an extra beat. |

Each surprise lasts about two seconds. A paused wallpaper stays paused afterwards.

## Install on macOS

1. Download **ThePresent-Mac-1.11.0.zip** from [Releases](https://github.com/Stayaccept/the-present/releases/latest). It runs on **macOS 14 or later** on both Apple silicon and Intel Macs.
2. Unzip it in Finder. Drag **当下即礼物.app** into Applications and open it. Fireworks plays on first launch.
3. Click 🎁 in the menu bar. The Mac app's menus are in Chinese. Pick a theme, choose a display, or use the controls below.

> [!NOTE]
> This build is ad hoc signed and has not been notarized by Apple. If macOS cannot verify the developer, check the [release and SHA-256 digest](https://github.com/Stayaccept/the-present/releases/tag/v1.11.0) and follow [Apple's guidance](https://support.apple.com/en-us/102445). Do not open the app if macOS says it is damaged or will harm your computer.

| Menu item | Action |
| --- | --- |
| 圣诞 · 雪松 / 春节 · 烟花 / 情人节 · 双星 | Christmas / Lunar New Year / Valentine’s Day |
| 暂停动画 / 继续播放 | Pause / resume. With Reduce Motion on, each wallpaper loads paused. |
| 显示 EDC | Show or hide the spinners. |
| 允许桌面互动 | Toggle click targets if they overlap desktop files. |
| 显示器 | Choose a display when multiple monitors are connected. |
| 退出并恢复桌面 | Quit and reveal your original wallpaper. |

Animations run locally with embedded fonts. The app adds no login item. On AC power it targets up to 120 fps during openings and interactions, then up to 60 fps at rest. On battery those limits drop to 60 and 30. Low Power Mode or serious thermal pressure caps both at 30. Rendering pauses while the desktop is fully covered or the display is asleep.

## Run from source

Open any of the three standalone HTML files in [当下即礼物](当下即礼物/) in a modern browser. **Space** pauses or resumes and **Enter** replays. No dependencies or network connection are needed.

The Mac app uses Swift, AppKit and WKWebView. On Apple silicon, install Xcode Command Line Tools with Swift 6, quit any running copy and run these commands from the repository root.

```sh
./当下即礼物/桌面版源码/build.sh
open "./当下即礼物/当下即礼物.app"
```

The script builds for `arm64` locally. See the [development guide](当下即礼物/开发手册.md) and [design notes](当下即礼物/创作手册.md) in Chinese.

[Stayaccept](https://github.com/Stayaccept) created The Present. [Codex](https://github.com/codex) helped build the interactive demo, capture the animated previews and write the Chinese and English READMEs.

IBM Plex Mono is embedded under the [SIL Open Font License 1.1](https://openfontlicense.org/open-font-license-official-text/). Each theme includes the copyright notice and full font license.

---

If a line reminded you of someone, send them the wallpaper. If you enjoyed the project, a **Star** helps others find it.

[What sentence would you like to see come to life next?](https://github.com/Stayaccept/the-present/issues/new)
