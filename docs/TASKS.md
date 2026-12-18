# Task board
owner: producer. Format: see CLAUDE.md. Newest milestone at the top.

## Milestone 0 — Concept and foundation

## T-001 Game design document
owner: game-designer · status: todo
paths: docs/GDD.md, data/tuning/**, data/levels/**
spec: the user's idea
acceptance:
- docs/GDD.md follows docs/templates/GDD.md and every rule is testable
- The user approves it

## T-002 Monetization plan
owner: monetization-strategist · status: todo
paths: docs/MONETIZATION.md, docs/reports/monetization-research.md
depends: T-001 (draft)
acceptance:
- Research cites 5+ comparable games with sources
- The user approves it

## T-003 Architecture, contracts and starter project
owner: technical-architect · status: todo
paths: docs/ARCHITECTURE.md, docs/DECISIONS.md, App/**, Packages/**, *.xcodeproj, *.xcworkspace, .gate-scheme
depends: T-001
acceptance:
- Starter app launches an empty RealityView scene on the simulator
- scripts/gate.sh passes
- security-compliance has reviewed the architecture
- The user approves it
