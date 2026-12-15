FROM golang:1.27-alpine AS builder
WORKDIR /src
COPY go.mod go.sum ./
RUN go mod download
COPY . .
RUN CGO_ENABLED=0 go build -ldflags="-s -w" -o /glance .

FROM gcr.io/distroless/static-debian12:nonroot
COPY --from=builder /glance /glance
COPY glance.yml /app/glance.yml
USER nonroot
EXPOSE 8080
ENTRYPOINT ["/glance", "--config", "/app/glance.yml"]