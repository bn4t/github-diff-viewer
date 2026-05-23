# GitHub Diff Viewer

A native macOS app for reviewing GitHub pull requests in a fast, focused desktop diff space. Built with SwiftUI and Liquid Glass for macOS 26.

![Unified diff view](docs/screenshots/diff-view.png)

## Features

- Browse open pull requests for any repository you have access to via the GitHub CLI
- Side-by-side **Split** view and inline **Unified** view, with synced scrolling
- Inline review comments rendered alongside the diff
- File tree with per-file additions / deletions and viewed state
- Syntax highlighting and large-file virtualization for fast scrolling
- Native dark Liquid Glass UI tuned for macOS 26

![Pull request switcher](docs/screenshots/pr-list.png)

## Requirements

- macOS 26 (Tahoe) or later
- Swift 6.3 toolchain (Xcode 26 or the matching Swift.org release)
- [GitHub CLI (`gh`)](https://cli.github.com), authenticated with `gh auth login`

The app shells out to `gh` for every GitHub call, so it inherits your CLI session. No tokens or credentials are stored in the app itself.

## Build & run

```sh
./script/build_and_run.sh           # build, package as .app, launch
./script/build_and_run.sh build     # build only
./script/build_and_run.sh --logs    # launch and stream process logs
./script/build_and_run.sh --debug   # launch under lldb
```

The script produces `dist/GitHubDiffViewer.app`. You can also build the executable target directly:

```sh
swift build
swift test
```

## Usage

1. Authenticate the GitHub CLI once: `gh auth login`.
2. Launch the app.
3. Enter a repository as `owner/name` (e.g. `cli/cli`) and press Return.
4. Pick a pull request from the switcher to load its files and review comments.
5. Toggle between **Split** and **Unified** in the toolbar, or open the file in GitHub via the toolbar link.

Keyboard shortcuts:

| Shortcut | Action |
| --- | --- |
| ⌘R | Refresh pull requests |
| ⌘, | Open Settings |

## Project layout

```
Sources/GitHubDiffViewer
  App/        SwiftUI app entry point
  Views/      ContentView, diff workspace, file tree, settings
  Stores/     PullRequestStore (Observation-based state)
  Services/   GitHubCLIClient, DiffParser, FileTreeBuilder
  Models/     GitHub and diff DTOs
  Support/    AppDesign, SyntaxHighlighter, Liquid Glass helpers
Tests/        Swift Testing unit tests
script/       build_and_run.sh
Resources/    App icon assets
```

## License

[MIT](LICENSE)
