# Build the React app.
FROM node:24-bookworm-slim AS build

WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci
COPY . .
RUN npm run build

# Serve the compiled files on an unprivileged port.
FROM nginxinc/nginx-unprivileged:alpine AS runtime
USER root
RUN apk upgrade --no-cache

COPY default.conf /etc/nginx/conf.d/default.conf
COPY --from=build /app/dist/ /usr/share/nginx/html/

FROM runtime
# Static configuration lets NGINX start without a shell entrypoint.
RUN mkdir -p /tmp/livepoll && apk del alpine-baselayout busybox busybox-binsh ssl_client
COPY --from=runtime /etc/passwd /etc/group /etc/
USER 101
EXPOSE 8080
ENTRYPOINT ["nginx"]
CMD ["-g", "daemon off;"]
