# Caddy 2.11.2 + DNS-01 Cloudflare – dùng chung cho .178 và vuminh-home
FROM caddy:2.11.2-builder AS build
RUN xcaddy build v2.11.2 --with github.com/caddy-dns/cloudflare
FROM caddy:2.11.2
COPY --from=build /usr/bin/caddy /usr/bin/caddy
