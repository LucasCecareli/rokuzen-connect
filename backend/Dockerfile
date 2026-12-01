# Build stage: compila o servidor Dart em binário nativo AOT (startup instantâneo)
FROM dart:stable AS build

WORKDIR /app
COPY pubspec.* ./
RUN dart pub get

COPY . .
RUN dart pub get --offline
RUN dart compile exe bin/server.dart -o bin/server

# Runtime stage: imagem enxuta com certificados CA (obrigatório para SSL/TLS do TiDB Cloud)
FROM debian:bookworm-slim

RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates && rm -rf /var/lib/apt/lists/*

WORKDIR /app
COPY --from=build /app/bin/server /app/bin/server

ENV SERVER_HOST=0.0.0.0
ENV PORT=8081
EXPOSE 8081

CMD ["/app/bin/server"]
