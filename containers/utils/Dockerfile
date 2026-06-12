# Utils Container for RNA-seq Pipeline
#
# Lightweight container with basic utilities for downloading files.
# Based on Alpine Linux for minimal image size (~5MB).

FROM alpine:3.19

LABEL maintainer="AWS Solutions Architect"
LABEL description="Lightweight utils container with wget for file downloads"
LABEL version="1.0.0"

RUN apk add --no-cache wget gzip

CMD ["/bin/sh"]
