# Dalil: project discussion pack

These pages describe Dalil for an academic review: what the system does and how it is built.
They cover how data is stored, protected and hashed, which tools and libraries are used and why,
and how the work was tested and shipped.

Every number on these pages was taken from the repository or the live backend on 21 December 2026.

| # | Page | What it answers |
|---|---|---|
| 1 | [Project overview](01-overview.md) | What Dalil is, who it is for, the main features, the project in numbers |
| 2 | [Architecture and design](02-architecture.md) | Layers, design patterns, dependency injection, concurrency, data flow |
| 3 | [Technologies, tools and libraries](03-technologies.md) | Languages, Apple frameworks, third-party packages, backend, developer tools |
| 4 | [Security, privacy and hashing](04-security-and-privacy.md) | Passwords, tokens, hashing, encryption, access control, secrets, privacy |
| 5 | [Database and backend](05-database.md) | PostgreSQL schema, row-level security, functions, storage, server functions |
| 6 | [AI and machine learning](06-ai-and-ml.md) | AI guide (RAG), voice, speech-to-text, the landmark classifier and its results |
| 7 | [Platform features](07-platform-features.md) | Apple Watch, widgets, AR, maps and emergency, accessibility, Arabic and English |
| 8 | [Testing and quality](08-testing-and-quality.md) | Unit, UI, database and server tests, CI, code conventions |
| 9 | [Deployment and project management](09-deployment.md) | Environments, configuration, Git, TestFlight, cost control |
| 10 | [Likely discussion questions](10-questions-and-answers.md) | Short answers to questions a committee is likely to ask |

## Dalil in one paragraph

Dalil (Arabic دليل, "guide") is a native iPhone, iPad and Apple Watch travel guide for Jordan.
It shows heritage sites, with guide text and narrated audio in Arabic and English. It includes an AI
tour guide that answers questions by text or voice, augmented-reality models of monuments, and an
on-device photo challenge that recognises the site in your photo. It also has a community feed,
achievements and levels, a store, Home Screen widgets and an emergency screen. The app is written in
Swift and SwiftUI. The backend is Supabase: PostgreSQL with row-level security, authentication, file
storage, and server functions written in TypeScript on Deno.
