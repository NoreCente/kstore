# Copyright 2026 KStore Authors
# Distributed under the terms of the MIT License

EAPI=8

DESCRIPTION="Wielodystrybucyjny sklep z aplikacjami (Quickshell + backend Go)"
HOMEPAGE="https://github.com/RedPands2221/kstore"
SRC_URI="https://github.com/RedPands2221/kstore/archive/refs/tags/v${PV}.tar.gz -> ${P}.tar.gz"

LICENSE="MIT"
SLOT="0"
KEYWORDS="~amd64 ~arm64"

BDEPEND=">=dev-lang/go-1.24"
RDEPEND="
	app-arch/libarchive
	dev-libs/glib:2
	dev-qt/qtdeclarative:6
	dev-util/desktop-file-utils
	gui-apps/quickshell
	x11-libs/libnotify
"

src_compile() {
	cd "${S}/backend" || die
	CGO_ENABLED=0 go build -trimpath -ldflags="-s -w" -o "${T}/kstore-backend" . || die
}

src_test() {
	cd "${S}/backend" || die
	go test ./... || die
}

src_install() {
	local dest="/usr/share/${PN}"
	insinto "${dest}"
	doins "${S}"/*.qml

	exeinto "${dest}"
	doexe "${T}/kstore-backend" \
		"${S}/kstore.sh" \
		"${S}/run-appimage.sh" \
		"${S}/deb-install.sh" \
		"${S}/askpass.sh" \
		"${S}/iconfile.sh"

	dosym "${dest}/kstore.sh" /usr/bin/kstore

	insinto /usr/share/applications
	doins "${S}/packaging/kstore.desktop"

	insinto /usr/share/icons/hicolor/scalable/apps
	doins "${S}/packaging/kstore.svg"

	dodoc "${S}/README.md"
	dodoc "${S}/LICENSE"
}

pkg_postinst() {
	einfo "Opcjonalne pakiety dla KStore:"
	einfo "  sys-apps/flatpak     - obsługa Flathub"
	einfo "  app-emulation/wine-staging - uruchamianie .exe/.msi"
	einfo "  gnome-extra/zenity lub kde-apps/kdialog - okna dialogowe"
	einfo "  gui-apps/wl-clipboard - kopiowanie komend"
}
