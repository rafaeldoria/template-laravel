# Default Laravel Factory

Reusable base for creating Laravel 13 projects with Docker on WSL.

## Structure
- `docker/`: reusable infrastructure
- `create-project.sh`: project generator
- `scaffold/`: base files copied into generated projects

## Create a project
```bash
cd /your-folder/your-project
./create-project.sh my-app
```

You can also provide custom ports:
```bash
./create-project.sh my-app 8091 5433
```

## Generated project structure
- `/your-folder/my-app/docker/docker-compose.yml`
- `/your-folder/my-app/docker/up.sh`
- `/your-folder/my-app/docker/down.sh`
- `/your-folder/my-app/src/`
- `/your-folder/my-app/.project.env`

## Start the project
```bash
cd /your-folder/my-app/docker
./up.sh
```

On the first `up`, the script creates a fresh Laravel 13 application inside `src/`.

## Stop the project
```bash
./down.sh
```

To remove the PostgreSQL volume as well:
```bash
./down.sh --purge
```

## Local project configuration
Each generated project receives a `.project.env` file with:
- `PROJECT_NAME`
- `APP_PORT`
- `DB_PORT`
- `DB_DATABASE`
- `DB_USERNAME`
- `DB_PASSWORD`

`docker/up.sh` uses these values to parameterize ports, volumes, network, and Laravel bootstrap.

