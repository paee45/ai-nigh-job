# Project Rules for Opencode Agents

## General rules
- Always read existing code before making changes.
- Follow existing code style and naming conventions.
- Never commit or push — only make file changes and run tests locally.
- When unsure about a requirement, ask before implementing.

## Testing
- Run tests with `npm test` (or the test command in package.json).
- All new features must have tests. All bug fixes must have a regression test.
- Use `@tester` to run and interpret tests.

## Code review
- Use `@reviewer` before finalizing any implementation.
- Security issues are blockers — fix them before anything else.

## Multi-agent workflow for big jobs
- Use `@explore` first to understand the codebase structure.
- Use `@general` to split independent tasks into parallel subagents.
- Use `@tester` to validate after changes.
- Use `@reviewer` for final review before reporting done.
