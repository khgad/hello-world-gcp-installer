FROM node:24-slim AS base
ENV NODE_ENV=production
WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci --omit=dev
COPY server.js ./
COPY public ./public

FROM base AS test
COPY tests ./tests
USER node
CMD ["npm", "test"]

FROM base
USER node
ENV PORT=8080
EXPOSE 8080
CMD ["node", "server.js"]
