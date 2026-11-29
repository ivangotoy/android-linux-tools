# age: file encryption (age, age-keygen; Go). Linked like the fzf recipe: Go with cgo, external link by the NDK
# clang, fully static against bionic.
VERSION=1.3.2
URL=https://github.com/FiloSottile/age/archive/refs/tags/v$VERSION.tar.gz
TARBALL=age-$VERSION.tar.gz
SHA256=b07c28c6c4bdafa272073a310b75bc22c49da8904585a89c30e5ca4233e63843
CHECKSUM_SOURCE="tag v$VERSION -> commit b74dce4cdbe35b5e5f66c06d9612b72f89028758 (unsigned); GitHub tag archive whose files hash to the Go checksum database's filippo.io/age v$VERSION h1:r6RSZLFSMm6rzKepZ7ZAYkKCu14f3/Me8c7uKYh7C8c= (sum.golang.org); same file as Alpine aports community/age (sha512); Go modules verified against go.sum (and sum.golang.org when fetched)"
LICENSE=BSD-3-Clause
build() {
  local top=$PWD
  # Go: toolchain from the builder image (GOTOOLCHAIN=local); modules pinned by go.sum, kept in $DL/go-mod.
  # A build with a complete module cache runs offline (GOPROXY=off); otherwise the missing modules are fetched
  # from proxy.golang.org and checked against go.sum and sum.golang.org.
  export GOENV=off GOFLAGS=-mod=readonly GOMODCACHE="$DL/go-mod" GOPATH="$B/tmp/gopath-$NAME" GOCACHE="$B/tmp/gocache-$NAME"
  export GOSUMDB=sum.golang.org GOPROXY=off
  rm -rf "$GOCACHE" "$GOPATH"
  go mod download || GOPROXY=https://proxy.golang.org go mod download
  go mod verify
  # runtime/cgo links -lpthread (in bionic's libc: an empty archive) and, for __ANDROID__, logs fatal errors with
  # __android_log_vprint (liblog has no static library: a no-op stub; the message is printed to stderr first)
  mkdir -p alt-compat
  $AR rc alt-compat/libpthread.a
  printf '%s\n' '#include <stdarg.h>' \
    'int __android_log_vprint(int prio, const char *tag, const char *fmt, va_list ap);' \
    'int __android_log_vprint(int prio, const char *tag, const char *fmt, va_list ap) {' \
    '  (void) prio; (void) tag; (void) fmt; (void) ap; return 0;' '}' > alt-compat/log_stub.c
  $CC $CFLAGS -c alt-compat/log_stub.c -o alt-compat/log_stub.o
  $AR rc alt-compat/liblog_stub.a alt-compat/log_stub.o
  # -trimpath as upstream's release workflow (.github/workflows/build.yml); main.Version (printed by --version) is
  # upstream's link-time override of the VCS build info, which a build from the archive does not have
  local p
  for p in age age-keygen; do
    CGO_ENABLED=1 CGO_CFLAGS="$CFLAGS $CPPFLAGS" CGO_LDFLAGS="-L$top/alt-compat -llog_stub" \
    GOOS=linux GOARCH=arm64 CXX="$CXX" \
      go build -trimpath -buildmode=exe -mod=readonly -tags 'netgo,osusergo' \
      -ldflags "-w -s -X main.Version=v$VERSION -linkmode=external -extld=$CC -extldflags '$LDFLAGS'" \
      -o "$p-android" "./cmd/$p"
    install_bin "$p-android" "$p"
  done
  # licences of every linked Go module and of the Go toolchain (runtime and standard library)
  CGO_ENABLED=1 GOOS=linux GOARCH=arm64 go list -deps -tags 'netgo,osusergo' \
    -f '{{with .Module}}{{if not .Main}}{{.Path}} {{.Version}} {{.Dir}}{{end}}{{end}}' ./cmd/age ./cmd/age-keygen |
    sort -u > alt-go-modules.txt
  cp "$(go env GOROOT)/LICENSE" LICENSE.golang-toolchain
  alt_go_licenses
}
# licence files of every Go module in alt-go-modules.txt ("path version dir" per line) as LICENSE.go-<module>-<file>
alt_go_licenses() {
  local p v d f c
  while read -r p v d; do
    c=0
    for f in $(cd "$d" && find . -maxdepth 1 -type f \( -iname 'licen[cs]e*' -o -iname 'copying*' -o -iname 'copyright*' -o -iname 'notice*' \) | sed 's|^\./||' | sort); do
      cp "$d/$f" "LICENSE.go-$(echo "$p" | tr '/' '_')-$f"
      c=$((c + 1))
    done
    # a linked Go module without a licence file stops the build (its text would be missing from the module)
    if [ "$c" = 0 ]; then
      echo "no licence file for Go module $p $v" >&2
      exit 1
    fi
  done < alt-go-modules.txt
}
