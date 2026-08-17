# Container image for MCP directory checks (Glama) and for running the server
# without a local Node toolchain.
#
# The server speaks MCP over stdio, so the container is run interactively and the
# protocol travels on stdin/stdout. Nothing is exposed on a port.
#
# SAMSARA_API_TOKEN is deliberately NOT required to start: an automated check must be
# able to connect and list tools without credentials. Calls fail with a clear message
# until a token is supplied.
#
#   docker build -t mcp-samsara .
#   docker run -i --rm -e SAMSARA_API_TOKEN=your-token mcp-samsara

# ---- build ----
FROM node:20-alpine AS build
WORKDIR /app

# Copy manifests first so dependency layers cache independently of source edits.
COPY package*.json tsconfig.json ./
# --ignore-scripts is required, not cosmetic: package.json defines
# "prepare": "npm run build", which npm runs automatically on install. At this point
# src/ has not been copied yet, so that build would run against nothing.
# `npm ci` needs a lockfile; fall back to `npm install` so a clean clone still builds.
RUN npm ci --ignore-scripts || npm install --ignore-scripts

COPY src ./src
RUN npm run build

# ---- runtime ----
FROM node:20-alpine
WORKDIR /app
ENV NODE_ENV=production

# Production dependencies only — the TypeScript toolchain stays in the build stage.
# --ignore-scripts again, and here it is load-bearing: without it the "prepare" script
# runs `tsc`, which is a devDependency that --omit=dev just excluded, and the image
# fails to build with "sh: tsc: not found".
COPY package*.json ./
RUN (npm ci --omit=dev --ignore-scripts || npm install --omit=dev --ignore-scripts) \
    && npm cache clean --force

COPY --from=build /app/build ./build

# Drop root. node:alpine ships an unprivileged `node` user.
USER node

ENTRYPOINT ["node", "build/index.js"]
