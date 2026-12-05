# Where a project keeps its databases

Look in these places, the first ones first. Take the host, port, database and user from them; never the password.

## Any project

| Where | What to read |
|---|---|
| `docker-compose.yml`, `compose.yaml` (and `*.override.yml`) | A service whose image is `postgres`, `mysql` or `mariadb`. Its `ports: "5433:5432"`: the left one is the port on the user's machine, so `:host "localhost" :port 5433`. Its environment: `POSTGRES_USER` (default `postgres`), `POSTGRES_DB` (default: the user); `MYSQL_DATABASE`, `MYSQL_USER` (else `root`). No `ports:`: other containers reach it, the user's machine doesn't; say so |
| `.env`, `.env.example`, `.env.local`, `.env.development` | `DATABASE_URL` and the like (below); `PGHOST`, `PGPORT`, `PGUSER`, `PGDATABASE`; `DB_HOST`, `DB_PORT`, `DB_DATABASE`, `DB_USERNAME`; `MYSQL_*` |
| `README`, `docs/`, `Makefile`, `scripts/` | How the team starts its database, and the commands it connects with (`psql -h ... -U ...`) |
| SQLite files | `*.sqlite`, `*.sqlite3`, `*.db` in the repository. A real one starts with `SQLite format 3` (`head -c 15 FILE`). Skip test fixtures and build output unless the user wants them |

A URL splits into a connection's keys:

```text
postgres://app:secret@db.example.com:5433/shop?sslmode=require
  :backend postgres :user "app" :host "db.example.com" :port 5433 :database "shop" :params (:sslmode "require")
  (secret: the password, for the user to save in the keyring; not in the file)

mysql://me@localhost:3306/shop          :backend mysql ...
sqlite:db/app.sqlite                    :backend sqlite :file "db/app.sqlite" (relative to the root)
```

`postgresql://` is PostgreSQL; `mariadb://` is `mysql`. A `${VAR}` in a URL: find the variable's value in the `.env`
files or the compose file.

## By framework

| Framework | Where |
|---|---|
| Spring Boot (Java, Kotlin) | `src/main/resources/application.yml` / `.properties` and their profiles (`application-dev.yml`): `spring.datasource.url` (`jdbc:postgresql://host:5432/db`, `jdbc:mysql://...`: drop `jdbc:`), `spring.datasource.username`; R2DBC's `spring.r2dbc.url` |
| Ktor, Micronaut, Quarkus | `application.conf` / `application.yml` / `application.properties`: `jdbcUrl`, `datasources.default.url`, `quarkus.datasource.jdbc.url` |
| Flyway, Liquibase | `flyway.conf` (`flyway.url`, `flyway.user`), `liquibase.properties` (`url`, `username`) |
| Rails | `config/database.yml`: `adapter` (`postgresql`, `mysql2`, `trilogy`, `sqlite3`), `host`, `port`, `database`, `username`; an environment per section (`development`, `test`, `production`) |
| Django | `settings.py` (or `settings/*.py`): `DATABASES['default']`: `ENGINE`, `NAME`, `HOST`, `PORT`, `USER`; often `dj_database_url` reading `DATABASE_URL` |
| Laravel | `.env`: `DB_CONNECTION`, `DB_HOST`, `DB_PORT`, `DB_DATABASE`, `DB_USERNAME`; `config/database.php` |
| Node | `prisma/schema.prisma` (`datasource db`: `provider`, `url = env("DATABASE_URL")`); `drizzle.config.ts`; `knexfile.js`; `ormconfig.*` / a TypeORM `DataSource`; Sequelize's `config/config.json` |
| Python | `alembic.ini` (`sqlalchemy.url`), SQLAlchemy's `create_engine(...)`, `pyproject.toml` / `settings` modules |
| Go, Rust, others | A config file (`config.yaml`, `.toml`) or the code: `sql.Open("postgres", ...)`, `pgxpool`, `sqlx`, `diesel.toml`, `DATABASE_URL` |

## Environments

A project often names several: local, test, staging, production.

- **Local** (a container, a file): add it. It's usually the one the user wants.
- **Test**: only if the user wants it; a test database is often emptied by each run.
- **Staging, production**: ask before adding them. When added, `:agent nil`, unless the user says otherwise. Their
  host is often behind a VPN or an SSH tunnel: ask how the user reaches it (a tunnel's local port is
  `:host "localhost"` and that port).
