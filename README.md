# Estancias Database

PostgreSQL database for employee scheduling, attendance, training and incident tracking.

## Database diagram

![Database diagram](concept/db-diagram.png)

## Requirements

- Docker
- Docker Compose v2

## Run it

1. Create your env file from the sample and set a real password:

   ```bash
   cp .env.sample .env
   ```

2. Start the database:

   ```bash
   docker compose up -d
   ```

3. Check that it is healthy:

   ```bash
   docker compose ps
   ```

4. Connect with `psql`:

   ```bash
   docker compose exec db psql -U estancias_user -d estancias
   ```

Use the values from your `.env` if you changed the user or database name.

## Configuration

Variables live in `.env` (ignored by git). `.env.sample` lists the defaults.

| Variable            | Description                          | Default          |
| ------------------- | ------------------------------------ | ---------------- |
| `POSTGRES_DB`       | Database name                        | `estancias`      |
| `POSTGRES_USER`     | Database user                        | `estancias_user` |
| `POSTGRES_PASSWORD` | Database password                    | `change_me`      |
| `POSTGRES_PORT`     | Host port, bound to `127.0.0.1` only | `5432`           |
| `TZ`                | Container time zone                  | `UTC`            |

## Migrations

SQL files in `migrations/` are mounted into `/docker-entrypoint-initdb.d`. The Postgres image runs them in ascending filename order, and only the first time the data volume is created.

To apply changes from scratch, remove the volume and start again. This deletes all data:

```bash
docker compose down -v
docker compose up -d
```

### Migration list
| File | Purpose |
|---|---|
| `001` to `004` | Initial schema, roles, Null rows, role permissions |
| `005-timestamptz-and-timezone` | `TIMESTAMPTZ` columns, UTC session time zone, `Subsidiary.timezone` |
| `006-personnel-and-lifecycle` | `PersonnelType`, hire and termination dates, `EmployeeChange` history (trigger), room/subsidiary check |
| `007-attendance-integrity` | Work date, room and shift snapshot, reason, `client_uuid`, one record per employee per day |
| `008-incidents` | Incident site, date, description, `client_uuid`, incident types |
| `009-capacitations` | Course site, dates, pending-state rules |
| `010-role-alias` | `RoleAlias` |
| `011-security-and-privacy` | `RevokedToken`, `PrivacyNoticeAcceptance`, `ArcoRequest` |
| `012-seed-new-permissions` | Permissions for courses and aliases |
| `013-constraints-and-indexes` | Remaining constraints and indexes |
| `014-*` | Six new permissions for Manager and Director, `LoginAttempt` table with index, `uq_permission_name` (see below) |

Notes for API code:

- A work day (`AssistanceRecord.work_date`) is a calendar day in the subsidiary's time zone, not in UTC.
- `room_id`, `schedule_id`, `occurred_at` and `work_date` of an attendance record are filled by a trigger when the insert omits them. `Incident.subsidiary_id` and `Capacitation.subsidiary_id` are filled from the creator the same way.
- `EmployeeChange` is written by a trigger. To record who made the change, run `SET LOCAL app.actor_id = '<employee id>'` in the same transaction.
- Subsidiary 0 on a course means a Foundation-wide course.

### Upgrading an existing volume

Postgres runs the files in `migrations/` only when the data volume is created. If you already have a volume, either recreate it (see above, deletes all data) or apply files 005 to 013 in order:

```bash
for f in migrations/00[5-9]-*.sql migrations/01[0-3]-*.sql; do
  docker compose exec -T db psql -v ON_ERROR_STOP=1 -U estancias_user -d estancias < "$f"
done
```

Employees that exist at that point get `hired_at` = the migration date.

## Development seed data
`seeds/dev-seed.sql` loads sample data. It is not a migration and is never run automatically. **Do not run it in production.**

- 2 Directors (`director1@seed.example.com`, `director2@seed.example.com`). They use the Null subsidiary and room (id 0).
- 6 subsidiaries named `Seed <city>`, each with 3 to 5 rooms.
- 15 to 20 employees per subsidiary: 1 Encargado (role Manager, `encargado.<n>@seed.example.com`), 1 Coordinator per room (`coordinador.<n>.<room>@seed.example.com`) and regular Employees.
- Personnel types: Administrative staff for the manager, Coordinator for coordinators, random among Lead teacher, Assistant, Kitchen staff and Cleaning staff for the rest.
- 2 schedules, Morning (07:00-14:00) and Afternoon (14:00-21:00), Monday to Friday. Every seeded employee gets one at random.
- Rooms are random but always belong to the employee's own subsidiary. The script checks this and rolls back if it fails.

With the database running:

```bash
docker compose exec -T db psql -U estancias_user -d estancias < seeds/dev-seed.sql
```

All seeded users share the password `Password123!`. The random generator is seeded, so an empty database always gets the same data. Running the script again skips existing rows and leaves existing subsidiaries untouched. If you loaded the previous version of the seed (`Seed Norte` and `Seed Sur`), reset the volume first with `docker compose down -v`.

## Migration 014 (API gap closure)

Migration 014 supports the new API endpoints. It does three things:

- Adds six permissions and grants them to the Manager and Director roles.
- Creates the `LoginAttempt` table, with an index for looking up recent attempts.
- Adds the constraint `uq_permission_name`, so a permission name can exist only once. This also makes the permission inserts safe to repeat.

It is applied like 005 to 013. To upgrade an existing volume, run the file after 013:

```bash
docker compose exec -T db psql -v ON_ERROR_STOP=1 -U estancias_user -d estancias < migrations/014-*.sql
```

## Load test seed data

`seeds/load-test-seed.sql` loads a large data set for load and coverage tests. It is not a migration and is never run automatically. **Do not run it in production.** It needs migrations 001 to 013 and does not depend on `dev-seed.sql`.

- 1 Director (`director.load@load.example.com`) in the Null subsidiary and room (id 0).
- 60 subsidiaries named `Load 1` to `Load 60`, each with 3 to 5 rooms.
- 21 to 23 employees per subsidiary (about 22), emails under `@load.example.com`: 1 Encargado (`encargado.load.<n>@`), 1 Coordinator per room (`coordinador.load.<n>.<room>@`) and regular Employees (`load.<n>.<k>@`). About 1,300 employees in total.
- 30 work days of attendance per employee (the last 30 weekdays before the day you run it): 85% `ON_TIME`, 10% `LATE`, 5% `ABSENT`. About 39,600 records. The Director gets none.
- About 15% of the rooms have `required_personal` = headcount + 1, so they are below the minimum on every day. The other rooms need half of their headcount, rounded up.
- The random generator is seeded. The data is the same on every empty database, except that the dates follow the day you run it. The script checks the counts and the percentages and rolls back if one is out of range.

With the database running:

```bash
docker compose exec -T db psql -v ON_ERROR_STOP=1 -U estancias_user -d estancias < seeds/load-test-seed.sql
```

All users share the password `Password123!`. It takes a few seconds. Running it again skips existing `Load <n>` subsidiaries and adds no duplicate attendance.

## Data persistence

Data is stored in the named volume `db_data`. It survives `docker compose down` and is only removed with `-v`.
