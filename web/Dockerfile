ARG BUILDPLATFORM

# Package the Spring Boot WAR with Java 25 (matches the build.gradle toolchain and the
# Gradle 9.3.0 wrapper). The Angular bundle is not built here; the WAR serves the
# frontend assets already committed under src/main/resources/static (see `make frontend`).
FROM --platform=$BUILDPLATFORM gradle:9.3.0-jdk25 AS gradle-build

WORKDIR /workspace

COPY --chown=gradle:gradle build.gradle settings.gradle ./

COPY --chown=gradle:gradle src/main ./src/main
RUN gradle --no-daemon bootWar -x test -x javadoc

# Run the Linux deployment image as an unprivileged user.
FROM eclipse-temurin:25-jre-noble

WORKDIR /app

# Apply OS security updates not yet in the base image.
RUN apt-get update \
    && apt-get upgrade -y --no-install-recommends \
    && rm -rf /var/lib/apt/lists/*

RUN groupadd --system evsexplore \
    && useradd --system --gid evsexplore --home-dir /app --shell /usr/sbin/nologin evsexplore

COPY --from=gradle-build --chown=evsexplore:evsexplore \
    /workspace/build/libs/evsexplore-*.war /app/evsexplore.war

USER evsexplore

# Fixed container port; remap with `docker run -p <host-port>:8080`.
EXPOSE 8080

# Exec form so java is PID 1 and receives SIGTERM from `docker stop`.
# server.port is pinned here so environment/profile settings cannot move the container port.
ENTRYPOINT ["java", "-Dserver.port=8080", "-jar", "/app/evsexplore.war"]
