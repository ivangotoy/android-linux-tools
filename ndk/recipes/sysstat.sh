VERSION=12.8.1
URL=https://sysstat.github.io/sysstat-packages/sysstat-$VERSION.tar.xz
SHA256=d068da50bca2c7aa866d03d4d468dd902c2abb1292832ce3ed4e11366058ba57
CHECKSUM_SOURCE="SHA1 a8edd9b13faac4c03cc30186b50ef379eab553cd published on sysstat.github.io/versions.html (verified at pin time; it is the .tar.xz)"
LICENSE=GPL-2.0-or-later
build() {
  configure_std --disable-sensors --disable-pcp --disable-documentation --disable-stripping --disable-file-attr \
    sa_lib_dir=/system/etc/android-linux-tools/libexec sa_dir=/data/local/var/log/sa conf_dir=/data/local/etc/sysconfig
  # sar starts its collector as SADC_PATH = sa_lib_dir/sadc: the module's libexec directory
  make -j"$JOBS" iostat pidstat mpstat sar sadc
  local p
  for p in iostat pidstat mpstat sar sadc; do install_bin "$p" "$p"; done
}
