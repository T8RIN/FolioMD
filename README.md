<div align="center">
<br>
<img src="./artwork/logo.png" width="180" alt="Folio MD">

# Folio MD

**A Markdown reader and editor for macOS**

Open a stack of notes, switch between them in one window, and edit the source when you need to.

<br>

<img alt="macOS 13+" src="https://img.shields.io/badge/macOS_13+-b2e8ff?logo=apple&logoColor=111827&style=for-the-badge">
<img alt="Swift" src="https://img.shields.io/badge/Swift-ff693d?logo=swift&logoColor=white&style=for-the-badge">
<img alt="AppKit" src="https://img.shields.io/badge/AppKit-376dff?logo=xcode&logoColor=white&style=for-the-badge">
<img alt="Markdown" src="https://img.shields.io/badge/Markdown-67ead5?logo=markdown&logoColor=101928&style=for-the-badge">

<br><br>

<a href="https://github.com/T8RIN/FolioMD/releases/latest"><img alt="Latest release" src="https://img.shields.io/github/v/release/T8RIN/FolioMD?style=for-the-badge&logo=github&color=9f54f5"></a>
<a href="https://github.com/T8RIN/FolioMD/releases"><img alt="Downloads" src="https://img.shields.io/github/downloads/T8RIN/FolioMD/total?style=for-the-badge&color=ff9500"></a>
<a href="https://github.com/T8RIN/FolioMD/stargazers"><img alt="Stars" src="https://img.shields.io/github/stars/T8RIN/FolioMD?style=for-the-badge&color=ffdf46"></a>

<br><br>

<a href="https://github.com/T8RIN/FolioMD/releases/latest/download/FolioMD.dmg"><img alt="Download DMG for Apple Silicon" src="https://img.shields.io/badge/Download_DMG-Apple_Silicon-087ef5?style=for-the-badge&logo=apple&logoColor=white"></a>

<br><br>

<img src="./artwork/preview.png" width="960" alt="Four Markdown files in Folio MD with a tip, exposure table and highlighted Kotlin code">
</div>

## Reading

Select several Markdown files in Finder and open them together. The sidebar appears with the second file and disappears when only one is left. Each document keeps its own reading position while open.

- Tables, task lists, footnotes, collapsible sections and GitHub-style alerts
- Syntax highlighting with a copy button on every code block
- Inline and display math with KaTeX
- Light and dark themes that follow macOS
- Local images inside the document folder and remote images over HTTPS

## Editing

Press **⌘E** to edit the UTF-8 source. Switch back to see the result before saving. You can move between files without losing pending edits. Folio asks before overwriting a file that changed on disk.

| Shortcut | Action |
| --- | --- |
| ⌘O / ⌘N | Open files / create a note |
| ⌘1 … ⌘9 | Jump to a document |
| ⌘E | Toggle reading and editing |
| ⌘F / ⌘G | Find / next match |
| ⌘= / ⌘− / ⌘0 | Zoom in / out / reset |
| ⌘S / ⇧⌘S | Save / save as |
| ⌘W | Close the current document |

## Install

[Download FolioMD.dmg](https://github.com/T8RIN/FolioMD/releases/latest/download/FolioMD.dmg), open it and drag **Folio MD** into **Applications**. The release is ad-hoc signed and has not been notarized by Apple. macOS may block the first launch. The current interface is in Russian.

To use Folio by default, select a Markdown file in Finder and choose **Get Info → Open with → Folio MD → Change All**.

## Build

Use Xcode 26 or newer with Icon Composer, Node.js and npm. The build targets the architecture of your Mac.

```sh
npm ci
./build.sh --dmg
```

The app and disk image appear in `build/`. Open `Folio.icon` in Icon Composer to edit the layered app icon.

## Credits

Built with [markdown-it](https://github.com/markdown-it/markdown-it), [highlight.js](https://highlightjs.org/), [KaTeX](https://katex.org/) and [DOMPurify](https://github.com/cure53/DOMPurify). Third-party notices are bundled in `Contents/Resources/Notices.txt`.

# ⚖️ License

[Apache License 2.0](./LICENSE.md)

```
Designed and developed by T8RIN © 2026

Licensed under the Apache License, Version 2.0 (the "License");
you may not use this file except in compliance with the License.
You may obtain a copy of the License at

    http://www.apache.org/licenses/LICENSE-2.0

Unless required by applicable law or agreed to in writing, software
distributed under the License is distributed on an "AS IS" BASIS,
WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
See the License for the specific language governing permissions and
limitations under the License.
```
