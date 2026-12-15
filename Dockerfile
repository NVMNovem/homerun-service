# Homerun service. Build: docker build -t homerun-service .
# Run:   docker run -p 8080:8080 -v homerun-data:/data -e HOMERUN_PUBLIC_URL=https://homerun.example.com homerun-service

FROM swift:6.2-noble AS build
WORKDIR /build
COPY Package.* ./
RUN swift package resolve
COPY Sources ./Sources
# SwiftPM needs the test target's folder to read the manifest, even for a release build.
COPY Tests ./Tests
RUN swift build -c release --static-swift-stdlib --product homerun-service \
 && mkdir /staging \
 && cp "$(swift build -c release --show-bin-path)/homerun-service" /staging/

FROM ubuntu:noble
RUN export DEBIAN_FRONTEND=noninteractive \
 && apt-get -q update \
 && apt-get -q install -y --no-install-recommends ca-certificates libjemalloc2 tzdata \
 && rm -rf /var/lib/apt/lists/* \
 && useradd --user-group --create-home --system --home-dir /app homerun \
 && mkdir /data && chown homerun:homerun /data && chmod 700 /data
WORKDIR /app
COPY --from=build /staging/homerun-service /app/
COPY Scripts/entrypoint.sh /app/entrypoint.sh
# No VOLUME instruction: Railway refuses it. Mount a volume at /data (docker run -v, Fly, Railway).
ENV HOMERUN_DATA_DIR=/data PORT=8080
EXPOSE 8080
# Starts as root only to give a freshly mounted volume to the service user, then drops to it.
ENTRYPOINT ["/app/entrypoint.sh"]
CMD ["serve", "--env", "production"]
