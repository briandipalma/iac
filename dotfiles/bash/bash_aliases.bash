# Common aliases shared between Termux/various Debian/Ubuntu machines

alias ..='cd ..'
alias g=git
alias l="ls --hyperlink=auto"
alias la="ls -A --hyperlink=auto"
alias ll="ls -l --hyperlink=auto"
alias lla="ls -Al --hyperlink=auto"

update() {
    if [[ $EUID -eq 0 ]]; then
        apt update && apt full-upgrade
    else
        sudo apt update && sudo apt full-upgrade
    fi
}

cleanup() {
    local sudo_cmd=()
    if [[ $EUID -ne 0 ]]; then
        sudo_cmd=(sudo)
    fi

    printf '\nRemoving unused packages\n'
    "${sudo_cmd[@]}" apt autoremove && "${sudo_cmd[@]}" apt autoclean

    printf '\nVacuuming systemd journal\n'
    "${sudo_cmd[@]}" journalctl --vacuum-size=500M

    printf '\nCleaning temporary files\n'
    "${sudo_cmd[@]}" systemd-tmpfiles --clean

    printf '\nDiscarding unused blocks on mounted filesystems\n'
    "${sudo_cmd[@]}" fstrim -av
}

# Host specific bash config
if [ -e "$HOME/.bash_local.bash" ]; then
    source "$HOME/.bash_local.bash"
fi
