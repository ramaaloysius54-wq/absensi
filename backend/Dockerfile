FROM node:24-bookworm-slim
WORKDIR /opt/rhris
ENV NODE_ENV=production NODE_OPTIONS=--max-old-space-size=192 MALLOC_ARENA_MAX=2
COPY package*.json ./
RUN npm ci --omit=dev --no-audit --no-fund && npm cache clean --force
COPY src/ ./src/
USER node
EXPOSE 8080
CMD ["node","src/index.js"]
