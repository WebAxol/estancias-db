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

## Data persistence

Data is stored in the named volume `db_data`. It survives `docker compose down` and is only removed with `-v`.
