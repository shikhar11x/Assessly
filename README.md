# Assessly

**An adaptive online assessment platform for colleges.** Faculty create and schedule tests, students take them in a distraction-aware exam interface, and results flow into class analytics. Built with Flutter Web, Node.js and PostgreSQL, with coding questions judged in an isolated sandbox.

> Status: active development. The core exam engine, role-based dashboards and coding judge work today. The AI features (adaptive difficulty, NLP grading of descriptive answers) are on the roadmap below.

## Features

**Exam engine**
- Random question selection per student (for example 5 from a bank of 10)
- Server-side timer: the deadline is stored on the server, so it cannot be tampered with from the browser
- Auto-save, auto-submit when time ends, one attempt per student (enforced by a database constraint)
- Question palette, mark for review, tab-switch detection
- Scheduling window (start and end time), attendance-based eligibility, negative marking
- Question types: MCQ, multiple select, true/false, fill in the blank, numeric (with tolerance), short and long answer, coding

**Coding questions**
- Browser code editor with Run (sample case) and Submit (all cases, hidden cases masked, partial credit)
- Student code never runs in the API process. It runs in a separate container with CPU, memory, process and output limits, a read-only filesystem and an unprivileged user

**Roles**
- **Student:** dashboard, assigned assessments, exam, detailed result
- **Teacher/Faculty:** assessments, question bank, CSV student import, assignment, submissions, analytics, results CSV export
- **Admin:** departments, courses, batches, enrollment, faculty accounts, platform stats, manage all assessments

**UI**
- Light and dark themes, Inter font, indigo accent
- Rebrand in one file (`lib/core/brand.dart`): name, tagline, accent colour

## Tech stack

| Layer | Technology |
|---|---|
| Frontend | Flutter Web (Dart), BLoC and Provider, fl_chart |
| Backend | Node.js, Express, JWT, Zod validation |
| Database | PostgreSQL 16 with SQL migrations |
| Code judge | Separate Node service running Python 3 in a sandboxed container |
| Tests | Jest and Supertest (backend), flutter_test (frontend) |
| Containers | Docker and Docker Compose |

## Project structure

```text
.
├── application/
│   ├── backend/
│   │   ├── src/                  Express API, database access, migrations and seeds
│   │   └── tests/                Backend unit and integration tests
│   ├── database/
│   │   ├── migrations/           Numbered PostgreSQL migrations
│   │   └── seed/                 Database seed assets
│   ├── execution-service/
│   │   └── src/                  Isolated code execution service
│   └── frontend/
│       └── assessly_flutter/
│           ├── assets/           Fonts and other app assets
│           ├── lib/              Flutter application source
│           ├── test/             Flutter tests
│           └── web/              Web entry point and assets
├── docker/                       Compose file, Dockerfiles and nginx config
├── docs/
│   └── evidence/                 Development and test evidence
├── sample-data/                  Example student CSV
├── screenshots/                  Application screenshots
└── scripts/                      Helper scripts
```


## Getting started

### Prerequisites
- Node.js 20 or newer
- Flutter SDK (stable) with web enabled
- Docker Desktop
- Git

### 1. Clone and configure

```powershell
git clone https://github.com/<your-username>/Assessly.git
cd Assessly
Copy-Item docker/.env.example docker/.env
Copy-Item application/backend/.env.example application/backend/.env
```

Edit both `.env` files. Use the same database password in both, set a long random `JWT_SECRET`, and use the same `EXECUTOR_TOKEN` in both. Never commit `.env` files (they are gitignored).

### 2. Start the database and code runner

```powershell
docker compose -f docker/docker-compose.yml --env-file docker/.env up -d postgres executor
```

Postgres is published on host port `5433` and the code runner on `4000`.

### 3. Run the backend

```powershell
cd application/backend
npm install
npm run migrate
npm run seed
npm run seed:admin
npm start
```

The API listens on `http://localhost:3000`. Health check: `http://localhost:3000/health`.

### 4. Run the frontend

```powershell
cd application/frontend/assessly_flutter
flutter pub get
flutter run -d chrome --web-port 8082
```

Make sure `CORS_ORIGIN` in `application/backend/.env` includes `http://localhost:8082`.

### Demo accounts

All demo accounts use the password `Demo@12345`. They exist only for local development. Do not use them in a real deployment.

| Role | Email |
|---|---|
| Admin | `admin@assessly.local` |
| Teacher | `teacher@assessly.local` |
| Student | `asha@assessly.local` |

A sample student CSV is in `sample-data/students.csv`.

## Running the tests

The integration tests need PostgreSQL running (step 2).

```powershell
cd application/backend
npm test                    # unit tests, no database needed
npm run test:integration    # API tests against the real database

cd ../frontend/assessly_flutter
flutter analyze
flutter test
```

If many integration tests fail at once with `ECONNREFUSED`, the database container is not running.

## Full stack in Docker (optional)

The compose file also defines the backend, a one-shot migration job and an nginx-served Flutter build:

```powershell
docker compose -f docker/docker-compose.yml --env-file docker/.env up -d --build
```

Then open `http://localhost:8090`. The first build downloads Flutter and can take several minutes.

## Rebranding for your college

Edit `application/frontend/assessly_flutter/lib/core/brand.dart`:

```dart
static const String name = 'Assessly';
static const String tagline = 'Adaptive assessments';
static const Color accent = Color(0xFF4F46E5);
```

## Security notes

- Passwords are hashed with bcrypt, and API access is protected by JWT and role checks
- Correct answers are never sent to the browser while an attempt is in progress
- All SQL uses parameterised queries
- Student code runs in a separate container: no capabilities, read-only filesystem, resource limits
- Known limitation: in local Docker the sandbox can still open outbound network connections. Block egress at your network layer in production
- A password change does not revoke tokens already issued (they expire after 2 hours)

## Roadmap

- [ ] Premium UI overhaul: teacher dashboard for multiple classes, student profile, redesigned exam screen
- [ ] Topic and concept tags on questions, weak-topic analysis
- [ ] Manual grading for short and long answers, result publishing, grades
- [ ] AI service (Python): automatic grading of short descriptive answers
- [ ] Adaptive tests: difficulty follows the learner's estimated ability
- [ ] Fairness report: AI marks compared with teacher marks
- [ ] Leaderboard, notifications, calendar
- [ ] Assignments with file upload, result PDF, email notifications
- [ ] Fullscreen enforcement, copy-paste restriction, activity log

## Contributing

Issues and pull requests are welcome. Please run the backend and frontend tests before opening a pull request.

## License

Add a license before sharing the repository publicly (MIT is a common choice for academic projects).
