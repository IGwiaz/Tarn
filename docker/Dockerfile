# Build from the top folder after: python3 tools/site.py site
FROM nginxinc/nginx-unprivileged:stable-alpine
ARG TARN_BUILD=0
ARG TARN_HOME=
COPY --chown=101:101 site /usr/share/nginx/html
COPY docker/nginx.conf /etc/nginx/conf.d/default.conf
COPY --chmod=755 docker/refresh.sh /docker-entrypoint.d/90-refresh.sh
USER root
RUN cd /usr/share/nginx/html && mv docker.html index.html && rm -f page-*.html version.json && echo "$TARN_BUILD" > build.txt && printf %s "$TARN_HOME" > /etc/tarn-home && chown -R 101:101 .
USER 101
EXPOSE 8080
