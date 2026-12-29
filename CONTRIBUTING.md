# Contributing to AI Meter

See the [build and test guide](SETUP.md) to run AI Meter locally.

## Code of Conduct

Please be respectful and constructive in all interactions. We're building something useful together.

## How to Contribute

### Reporting Bugs

1. Check if the issue already exists in [GitHub Issues](https://github.com/francisbrero/claude-meter/issues)
2. If not, create a new issue with:
   - Clear, descriptive title
   - Steps to reproduce the bug
   - Expected vs actual behavior
   - macOS version, AI Meter release or commit, and affected provider
   - Any relevant screenshots or error messages

Remove account details from screenshots and logs. Never post tokens or authentication files.

### Suggesting Features

1. Check existing issues and milestones for similar suggestions
2. Create a new issue with the `enhancement` label
3. Describe the feature and why it would be useful
4. Include mockups or examples if applicable

### Submitting Code Changes

We use a fork-and-pull-request workflow. **Direct pushes to the main repository are not allowed.**

#### Setup

1. **Fork the repository** on GitHub
2. **Clone your fork** locally:
   ```bash
   git clone https://github.com/YOUR_USERNAME/claude-meter.git
   cd claude-meter
   ```
3. **Add the upstream remote**:
   ```bash
   git remote add upstream https://github.com/francisbrero/claude-meter.git
   ```

#### Making Changes

1. **Create a feature branch** from `master`:
   ```bash
   git checkout master
   git pull upstream master
   git checkout -b feature/your-feature-name
   ```

2. **Make your changes** following our coding standards (see below)

3. **Build and test** your changes. Follow the [project setup](SETUP.md#change-the-xcode-project) if you added files or changed target settings.
   ```bash
   xcodebuild -project ClaudeMeter/AIMeter.xcodeproj -scheme AIMeter -destination 'platform=macOS' test
   ```

4. **Commit your changes** with clear, descriptive messages:
   ```bash
   git commit -m "feat: Add your feature description"
   ```

   We follow [Conventional Commits](https://www.conventionalcommits.org/):
   - `feat:` - New features
   - `fix:` - Bug fixes
   - `docs:` - Documentation changes
   - `refactor:` - Code refactoring
   - `chore:` - Maintenance tasks

5. **Push to your fork**:
   ```bash
   git push origin feature/your-feature-name
   ```

6. **Create a Pull Request** on GitHub:
   - Target the `master` branch
   - Fill out the PR template
   - Link any related issues
   - Wait for review

#### Pull Request Guidelines

- Keep PRs focused on a single change
- Update documentation if needed
- Ensure the app builds without errors
- Test on macOS 13.0+ if possible
- Respond to review feedback promptly

## Coding Standards

### Swift Style

- Use Swift's native naming conventions (camelCase for variables/functions, PascalCase for types)
- Keep functions focused and concise
- Add comments for complex logic, but prefer self-documenting code
- Use `@MainActor` for UI-related classes
- Handle errors gracefully with user-friendly messages

### Project Structure

```text
ClaudeMeter/
├── ClaudeMeter/
│   ├── AIMeterApp.swift       # Menu bar item and app lifecycle
│   ├── Views/                 # SwiftUI panel and settings
│   ├── Models/                # Usage limits and display modes
│   ├── Services/              # Provider requests, cache and alerts
│   ├── Assets.xcassets/       # App icon
│   └── Resources/             # Provider icons
├── Tests/                     # Offline unit tests
└── project.yml                # XcodeGen project definition
```

### Dependencies

- We aim to keep dependencies minimal
- Use native frameworks (SwiftUI, AppKit, Security) when possible
- Discuss new dependencies in an issue before adding them

## Manual checks

Use the [sign-in instructions](README.md#get-started) for Claude Code or Codex. Check the menu bar and panel in both light and dark mode. For changes to Auto, verify that each provider highlights its own highest percentage. If you need help, search [GitHub Issues](https://github.com/francisbrero/claude-meter/issues) or open a new issue.

## License

By contributing, you agree that your contributions will be licensed under the same license as the project (MIT).

---

Thank you for contributing! 🎉
