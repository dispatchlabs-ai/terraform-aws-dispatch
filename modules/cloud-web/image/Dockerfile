FROM node:24.24.0-alpine3.24@sha256:0a86784c21bbebb1d901d01fcfb06659da580c0d7e81a712d93e4fa2fb3a89f0 AS base
WORKDIR /app

FROM base AS deps
RUN wget -q https://truststore.pki.rds.amazonaws.com/global/global-bundle.pem -O /tmp/aws-rds-global-bundle.pem
COPY package.json package-lock.json ./
RUN npm ci --omit=dev --no-audit --no-fund

FROM deps AS metadata
COPY definitions/ ./
COPY web/catalog.mjs web/versions.mjs web/
RUN node web/catalog.mjs

# Runtime needs only Node, its shared libraries, the two CA bundles and the app.
FROM base AS runtime
RUN mkdir -p /runtime/etc/apk && cp -r /etc/apk/keys /etc/apk/repositories /runtime/etc/apk/ \
  && apk --root /runtime --initdb add --no-scripts --no-cache libstdc++ ca-certificates-bundle alpine-release

FROM scratch
COPY --from=runtime /runtime/ /
COPY --from=base /usr/local/bin/node /usr/local/bin/node
COPY --from=base /etc/passwd /etc/group /etc/
WORKDIR /app
COPY --from=deps /tmp/aws-rds-global-bundle.pem /etc/ssl/certs/aws-rds-global-bundle.pem
COPY --from=deps /app/node_modules node_modules/
COPY --from=metadata /app/web/catalog.json web/catalog.json
COPY --chown=1000:1000 --chmod=0400 web/auth.mjs web/history.mjs web/serve.mjs web/versions.mjs web/
USER 1000:1000
ENV NODE_ENV=production DATABASE_CA_FILE=/etc/ssl/certs/aws-rds-global-bundle.pem \
    DISPATCH_HOST=0.0.0.0
EXPOSE 4319
CMD ["/usr/local/bin/node", "/app/web/serve.mjs"]
