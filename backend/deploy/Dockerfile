# Songjog API image for the test server. Build context: the backend/ folder.
FROM node:20-bookworm-slim AS build
WORKDIR /app/api
COPY api/package.json api/package-lock.json* ./
RUN if [ -f package-lock.json ]; then npm ci --no-audit --no-fund; \
    else npm install --no-audit --no-fund; fi
COPY api/ ./
RUN npm run build && npm prune --omit=dev

FROM node:20-bookworm-slim
ENV NODE_ENV=production \
    LOCALES_DIR=/app/locales \
    PORT=3000
WORKDIR /app/api
COPY --from=build /app/api/node_modules ./node_modules
COPY --from=build /app/api/dist ./dist
COPY --from=build /app/api/package.json ./
COPY locales /app/locales
COPY docs/data-model/phase-1-schema.sql /app/sql/phase-1-schema.sql
COPY docs/data-model/migrations /app/sql/migrations
COPY deploy/migrate.cjs /app/api/migrate.cjs
USER node
EXPOSE 3000
# Bring the database up to date, then serve. Render and similar hosts give
# no shell step, so migrations run here.
CMD ["sh", "-c", "node migrate.cjs && node dist/main.js"]
