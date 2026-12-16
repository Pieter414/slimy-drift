FROM golang:1.27-alpine@sha256:116c17d8c68fa18fe4d06e6701246279c4640780f2b45d91282fa33b3bc8e3b1 AS build
WORKDIR /src
COPY go.mod go.sum ./
RUN go mod download && go mod verify
COPY . .
RUN mkdir -p /out/saves && CGO_ENABLED=0 go build -mod=readonly -trimpath -ldflags="-s -w" -o /out/slimmy-server .

FROM scratch
COPY LICENSE /LICENSE
COPY --from=build /out/slimmy-server /slimmy-server
COPY --chown=65532:65532 --from=build /out/saves /data
USER 65532:65532
ENV LISTEN_ADDR=:8787
EXPOSE 8787
HEALTHCHECK --interval=20s --timeout=4s --start-period=5s --retries=3 \
  CMD ["/slimmy-server", "healthcheck"]
ENTRYPOINT ["/slimmy-server"]
