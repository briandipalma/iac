function cleanup --description 'free disk space on pacman based systems'
    printf '\nRemoving orphaned packages\n'
    set -l orphans (pacman -Qdtq)
    if test (count $orphans) -gt 0
        sudo pacman -Rns $orphans
    else
        echo 'No orphaned packages'
    end

    printf '\nCleaning package cache\n'
    if type -q paccache
        # Keep the two most recent versions of installed packages, drop all
        # versions of uninstalled ones
        sudo paccache -rk2
        sudo paccache -ruk0
    else
        sudo pacman -Sc
    end

    if type -q flatpak
        printf '\nRemoving unused flatpak runtimes\n'
        flatpak uninstall --unused
    end

    if type -q trash-empty
        printf '\nEmptying trash of items older than 30 days\n'
        trash-empty 30
    end

    printf '\nVacuuming systemd journal\n'
    sudo journalctl --vacuum-size=500M

    printf '\nCleaning temporary files\n'
    sudo systemd-tmpfiles --clean

    printf '\nDiscarding unused blocks on mounted filesystems\n'
    sudo fstrim -av
end
