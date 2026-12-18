#!/bin/sh
# Okno z pytaniem o hasło dla sudo (SUDO_ASKPASS). Hasło wpisuje użytkownik; sudo zapamiętuje je
# na kilka minut, więc cała instalacja z AUR pyta tylko raz (zamiast osobnego okna polkit na każdy krok).
if command -v zenity >/dev/null 2>&1; then
    exec zenity --password --title="AppStore – hasło administratora" 2>/dev/null
elif command -v kdialog >/dev/null 2>&1; then
    exec kdialog --password "AppStore – hasło administratora"
fi
echo "BŁĄD: Brak zenity lub kdialog – zainstaluj jedno z nich, aby wpisywać hasło w oknie graficznym." >&2
exit 1
