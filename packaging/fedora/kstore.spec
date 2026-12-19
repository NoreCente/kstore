Name:           kstore
Version:        7.4.0
Release:        1%{?dist}
Summary:        Multi-distro application store for Quickshell (pure-Go backend)
License:        MIT
URL:            https://github.com/RedPands2221/kstore
Source0:        %{url}/archive/refs/tags/v%{version}.tar.gz

BuildRequires:  golang >= 1.24
Requires:       quickshell
Requires:       libarchive
Requires:       libnotify
Requires:       glib2
Requires:       desktop-file-utils
Recommends:     flatpak
Recommends:     wine
Recommends:     zenity
Recommends:     wl-clipboard

%description
KStore is a modern multi-distro application store powered by Quickshell (Qt 6 / QML)
and a zero-dependency Go backend. Supports native package managers (Arch/AUR, APT,
DNF, Zypper, Nix, Portage, XBPS, APK, eopkg), Flathub, AppImageHub, GitHub Releases,
and Windows .exe/.msi apps via Wine.

%prep
%autosetup

%build
cd backend
export CGO_ENABLED=0
go build -trimpath -ldflags="-s -w" -o %{_builddir}/kstore-backend .

%check
cd backend
go test ./...

%install
install -d %{buildroot}%{_datadir}/%{name} %{buildroot}%{_bindir}
install -m644 *.qml %{buildroot}%{_datadir}/%{name}/
install -m755 \
    %{_builddir}/kstore-backend \
    kstore.sh run-appimage.sh deb-install.sh askpass.sh iconfile.sh \
    %{buildroot}%{_datadir}/%{name}/
ln -s %{_datadir}/%{name}/kstore.sh %{buildroot}%{_bindir}/%{name}
install -Dm644 packaging/kstore.desktop %{buildroot}%{_datadir}/applications/kstore.desktop
install -Dm644 packaging/kstore.svg %{buildroot}%{_datadir}/icons/hicolor/scalable/apps/kstore.svg
install -Dm644 README.md %{buildroot}%{_docdir}/%{name}/README.md
install -Dm644 LICENSE %{buildroot}%{_licensedir}/%{name}/LICENSE

%files
%license LICENSE
%doc README.md
%{_bindir}/%{name}
%{_datadir}/%{name}/
%{_datadir}/applications/kstore.desktop
%{_datadir}/icons/hicolor/scalable/apps/kstore.svg

%changelog
* Sat Dec 19 2026 KStore Maintainers - 7.4.0-1
- Multi-distro backend support (Arch, APT, DNF, Zypper, Nix, Portage, XBPS, APK, eopkg)
