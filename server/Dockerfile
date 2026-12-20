# The lobby server for Attack On Planets, for Render (or any Docker host).
# It runs Godot without a window and only the lobby script, so it is small and cheap.
FROM debian:bookworm-slim

ARG GODOT_VERSION=4.7.2
RUN apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates wget unzip libfontconfig1 \
 && rm -rf /var/lib/apt/lists/* \
 && wget -q "https://github.com/godotengine/godot/releases/download/${GODOT_VERSION}-stable/Godot_v${GODOT_VERSION}-stable_linux.x86_64.zip" -O /tmp/godot.zip \
 && unzip -q /tmp/godot.zip -d /tmp \
 && mv "/tmp/Godot_v${GODOT_VERSION}-stable_linux.x86_64" /usr/local/bin/godot \
 && chmod +x /usr/local/bin/godot \
 && rm /tmp/godot.zip

WORKDIR /app
# only what the lobby needs: the project file and the server script
COPY project.godot /app/project.godot
COPY server /app/server

# Render tells the server which port to use in $PORT
ENV PORT=10000
EXPOSE 10000
CMD ["godot", "--headless", "--path", "/app", "--script", "res://server/lobby_server.gd"]
