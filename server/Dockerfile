FROM node:24-alpine3.24 AS dependencies
WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci --omit=dev

# Keep npm and build utilities out of the deployed image.
FROM alpine:3.24 AS runtime
RUN apk upgrade --no-cache && apk add --no-cache ca-certificates libstdc++
COPY --from=dependencies /usr/local/bin/node /usr/local/bin/node

WORKDIR /app
ENV NODE_ENV=production
COPY --from=dependencies /app/node_modules ./node_modules
COPY . .

FROM runtime
# Node runs directly and needs no BusyBox applets in the runtime.
RUN mkdir -p /tmp/livepoll && apk del alpine-baselayout busybox busybox-binsh ssl_client
COPY --from=runtime /etc/passwd /etc/group /etc/
USER 1000
EXPOSE 5000
CMD ["node", "server.js"]
