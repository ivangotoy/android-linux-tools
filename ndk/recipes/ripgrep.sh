# ripgrep (rg): Rust, built with cargo against Cargo.lock; the linker is the NDK clang at API $API
VERSION=16.0.0
URL=https://github.com/BurntSushi/ripgrep/archive/refs/tags/$VERSION.tar.gz
TARBALL=ripgrep-$VERSION.tar.gz
SHA256=17e7a1a0db80ed9618a0963c7ae4aecb8fce25c70cf7ebed514daf2b38a0d153
CHECKSUM_SOURCE="tag $VERSION -> commit 669cb4c755db20b26c3af3d923c042ae224c7496 (GitHub-verified signature on the tag object); GitHub tag archive, sha256 recorded at pin time; crates verified by cargo against the checksums in Cargo.lock"
LICENSE="(Unlicense OR MIT) AND BSD-3-Clause AND BSD-3-Clause WITH PCRE2-exception"
# PIE against the system libc/libm/libdl (Rust's std for aarch64-linux-android); every crate is linked statically
LINKAGE=dynamic
build() {
  # licence notices that exist only in the headers of compiled files (REFERENCES.md), into LICENSE.source-notices
  alt_source_notices LICENSE.source-notices crates/core/flags/complete/rg.zsh
  # Rust: toolchain from the builder image; crates pinned by Cargo.lock (--locked), kept in $DL/cargo-home.
  # A build with a complete crate cache runs offline; otherwise the missing crates are downloaded from crates.io
  # and checked against the Cargo.lock checksums.
  export CARGO_HOME="$DL/cargo-home" CARGO_TARGET_DIR="$PWD/target" CARGO_INCREMENTAL=0 CARGO_TERM_COLOR=never
  export CARGO_TARGET_AARCH64_LINUX_ANDROID_LINKER="$CC" CC_aarch64_linux_android="$CC" AR_aarch64_linux_android="$AR"
  export RUSTFLAGS="--remap-path-prefix=$CARGO_HOME=/cargo --remap-path-prefix=$PWD=/usr/src/$NAME -C link-arg=-Wl,--build-id=sha1 -C strip=none"
  # the builder's host target too: alt_crate_licenses runs `cargo tree --offline`, which also resolves the host
  # platform's dependencies (Cargo.lock has x86-only ones, e.g. core_detect for encoding_rs)
  env -u CFLAGS -u CXXFLAGS -u CPPFLAGS -u LDFLAGS \
    cargo fetch --locked --offline --target aarch64-linux-android --target x86_64-unknown-linux-gnu ||
    env -u CFLAGS -u CXXFLAGS -u CPPFLAGS -u LDFLAGS \
      cargo fetch --locked --target aarch64-linux-android --target x86_64-unknown-linux-gnu
  # CFLAGS/LDFLAGS of env.sh are for the NDK clang; build scripts run on the builder: not passed to cargo
  # -P/--pcre2: the pcre2 feature; PCRE2_SYS_STATIC=1 makes pcre2-sys compile its bundled PCRE2 (C, through
  # CC_aarch64_linux_android; no JIT for this target) instead of probing pkg-config
  export PCRE2_SYS_STATIC=1
  env -u CFLAGS -u CXXFLAGS -u CPPFLAGS -u LDFLAGS \
    cargo build -j "$JOBS" --release --locked --offline --target aarch64-linux-android --features pcre2
  install_bin target/aarch64-linux-android/release/rg rg
  # the Unlicense text (the MIT text is LICENSE-MIT; COPYING explains the dual licence)
  cp UNLICENSE LICENSE.UNLICENSE
  alt_crate_licenses
  alt_rust_std_licenses
}
# Rust's standard library is linked into the program too (cargo tree does not list it): its notice file and
# the MIT and Apache-2.0 texts from the toolchain of the builder image
alt_rust_std_licenses() {
  local d
  d="$(rustc --print sysroot)/share/doc/rust"
  cp "$d/COPYRIGHT-library.html" LICENSE.rust-std-COPYRIGHT-library.html
  cp "$d/licenses/MIT.txt" LICENSE.rust-std-MIT.txt
  cp "$d/licenses/Apache-2.0.txt" LICENSE.rust-std-Apache-2.0.txt
}
# licences of every crate linked into the program: cargo tree of the target's normal and build dependencies
alt_crate_licenses() {
  env -u CFLAGS -u CXXFLAGS -u CPPFLAGS -u LDFLAGS cargo tree --locked --offline --target aarch64-linux-android \
    --features pcre2 -e normal,build --prefix none --format '{p}|{l}' | grep -v "($PWD" | sed -e 's/ (proc-macro)//' -e 's/ (\*)$//' | sort -u > alt-crates.txt
  local n v l d f c
  echo 'Rust crates linked into this program (name version licence):' > LICENSE.crates.txt
  while IFS='|' read -r n l; do
    v=${n#* v}; n=${n%% *}
    echo "$n $v $l" >> LICENSE.crates.txt
    c=0
    for d in "$CARGO_HOME"/registry/src/*/"$n-$v"; do
      for f in $(cd "$d" && find . -maxdepth 1 -type f \( -iname 'licen[cs]e*' -o -iname 'copying*' -o -iname 'unlicense*' -o -iname 'copyright*' -o -iname 'notice*' \) | sed 's|^\./||' | sort); do
        cp "$d/$f" "LICENSE.crate-$n-$v-$f"
        c=$((c + 1))
      done
      # pcre2-sys compiles the PCRE2 sources it bundles (upstream/), whose licence notice is only in their headers
      # (University of Cambridge; these two carry every year range of the others); the files are named relative to
      # the crate (no crate-cache path in the module)
      if [ "$n" = pcre2-sys ]; then
        alt_source_notices LICENSE.pcre2-source-notices "$d/upstream/src/pcre2_compile.c" "$d/upstream/src/pcre2_match.c"
        sed -i "/^== /s|$d/|$n-$v/|g" LICENSE.pcre2-source-notices
      fi
    done
    # a linked crate without a licence file stops the build (its text would be missing from the module)
    if [ "$c" = 0 ]; then
      echo "no licence file for crate $n $v" >&2
      exit 1
    fi
  done < alt-crates.txt
  [ "$(wc -l < alt-crates.txt)" -gt 5 ]
  # the pcre2 feature links PCRE2: its notice must be there
  if [ ! -s LICENSE.pcre2-source-notices ]; then
    echo "no PCRE2 notice (crate pcre2-sys not in cargo tree)" >&2
    exit 1
  fi
}
