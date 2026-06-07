ARG CERTDATA_VERSION="f2e816d18e74480775f74a2620f48c4d4dc51b7e"
ARG CACERTS_VERSION="721ff6606b8c145755691d6cf87088ae7ff3d346"

FROM stagex/core-busybox@sha256:5a09b2fa65d462108aafac6484d184439bee92d604124b8547a77d6f79d6da60 AS busybox
FROM stagex/core-make@sha256:739a3d4989618d41885fb837dd04acb9dc4a3dee6a22edea33b2b5ddf33ecf91 AS make
FROM stagex/core-musl@sha256:42fd2ed18ac4d6336f08f1b6345e0bb7bc5570450a40e7255b6da79868bd2d6b AS musl
FROM stagex/core-llvm@sha256:b7aaaad0bf89754f1426d2cd6d97f95d1703e32dd8a27eb6572d1c46bfd45ba0 AS llvm
FROM stagex/core-mold@sha256:a9764fd68e10b469baa12bd6730c53ead9740073ea9c78adc93ebc67e9717299 AS mold
FROM stagex/core-onetbb@sha256:efe2974994f4379786ba7c113a9a7b1f80853d49d17a440a24b1a06a9604f23c AS onetbb
FROM stagex/core-libzstd@sha256:bfe96f975a2a2a7a48aeb418b44accc79dd26d601a94d9f02b0562eaa0f89fdd AS libzstd
FROM stagex/core-zlib@sha256:5a21327b58c2ceeb3283a960540e19d9c35944961c68a7254e36056bf6f7d2d9 AS zlib
FROM stagex/core-openssl@sha256:f064366d8f30e6c9644da88f9d125d35f80933546d4b21e2ab86286b86af731a AS openssl
FROM stagex/core-perl@sha256:8fd254741399dba7904bd2a6b8b028f8f49cbe7e2af2024a538f8f52e8aa2e14 AS perl

FROM scratch AS fetch
ARG CERTDATA_VERSION
ARG CACERTS_VERSION
COPY --from=busybox . /
ADD \
  --checksum=sha256:8944ec6b572b577daee4fc681a425881f841ec2660e4cb5f0eee727f84620697 \
  https://hg.mozilla.org/projects/nss/raw-file/${CERTDATA_VERSION}/lib/ckfw/builtins/certdata.txt \
  /
ADD \
  --checksum=sha256:466dac62a40edf80fb496dc032f17ac454aa8a14cc02e649a02d33349d19e61c \
  https://gitlab.alpinelinux.org/alpine/ca-certificates/-/archive/${CACERTS_VERSION}/ca-certificates-${CACERTS_VERSION}.tar.gz \
  /
RUN tar -zxvf /ca-certificates-${CACERTS_VERSION}.tar.gz

FROM scratch AS build
ARG CACERTS_VERSION
COPY --from=busybox . /
COPY --from=make . /
COPY --from=musl . /
COPY --from=llvm . /
COPY --from=mold . /
COPY --from=onetbb . /
COPY --from=libzstd . /
COPY --from=zlib . /
COPY --from=openssl . /
COPY --from=perl . /
COPY --from=fetch /ca-certificates-${CACERTS_VERSION} /ca-certificates-${CACERTS_VERSION}
COPY --from=fetch /certdata.txt /
WORKDIR /ca-certificates-${CACERTS_VERSION}
ADD *.patch .
RUN --network=none <<-EOF
	set -eux
	patch -p1 < remove-timestamp.patch
	rm -f ./certdata.txt
	mv ../certdata.txt ./certdata.txt
	make
	make install DESTDIR=/rootfs
	mv cert.pem /rootfs/etc/ssl/certs/ca-certificates.crt
	ln -s certs/ca-certificates.crt /rootfs/etc/ssl/cert.pem
	# OpenSSL 1.1 compat
	mkdir -p /rootfs/etc/ssl1.1
	ln -s ../ssl/certs /rootfs/etc/ssl1.1/
	ln -s ../ssl/cert.pem /rootfs/etc/ssl1.1/
EOF

FROM stagex/core-filesystem@sha256:da28831927652291b0fa573092fd41c8c96ca181ea224df7bff40e1833c3db13 AS package
COPY --from=build /rootfs/ /
