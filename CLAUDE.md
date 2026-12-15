# CLAUDE.md

## Behavioral Rules

### Changes go straight to main

WebWorks pushes changes to `main` with no pull request (CONTRIBUTING.md "Submitting Changes"). A push that changes `plugins/` reaches plugin users on their next update, so run the checks below and bump the version before it. Never force-push.

### Version bump before push

Run the bump script before pushing to `main`; include the bump in the change:

```bash
scripts/bump-version.sh [patch|minor|major]
```

### Skill content

Write and review skill content against CONTRIBUTING.md "Skill Content Standard".

### New Python Tools

Create new skill Python tools by copying `templates/skill-python-tool.py` — it bakes in the UTF-8 conventions that Windows locale codepages otherwise break. Rules in CONTRIBUTING.md "New Python Tools".

### Version markers

One `main` serves every supported ePublisher version. Mark content that is not true for all of them as CONTRIBUTING.md "Version Markers" says, list a new version or build in the epublisher skill's `references/version-compatibility.md`, and run before you push:

```bash
python scripts/check-version-markers.py
```

### Plans vs. Issues

Once a plan becomes a GitHub issue, the issue is authoritative; local plan files are temporary working documents. Convention: `docs/solutions/plan-documents-workflow.md`.

## Documented Solutions

`docs/solutions/` — documented solutions to past problems (bugs, best practices, workflow patterns). Consult when implementing or debugging in documented areas.
