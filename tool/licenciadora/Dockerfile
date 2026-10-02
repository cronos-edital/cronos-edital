FROM dart:stable

WORKDIR /app
COPY pubspec.yaml pubspec.lock ./
RUN dart pub get
COPY . .
RUN dart build cli -t bin/ferramenta_gerar_licenca.dart -o /tmp/cli-build \
    && cp -R /tmp/cli-build/bundle/. /app/

ENV HOST=0.0.0.0
ENV PORT=8787
ENV LICENSE_DATA_DIR=/app/data
EXPOSE 8787
VOLUME ["/app/data"]

CMD ["/app/bin/ferramenta_gerar_licenca"]
