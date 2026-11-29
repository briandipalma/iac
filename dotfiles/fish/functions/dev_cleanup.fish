function dev_cleanup --description 'free disk space used by developer tool caches'
    printf '\nRemoving Gradle daemon logs\n'
    if pgrep -f GradleDaemon >/dev/null
        echo 'Skipped: a Gradle daemon is running (stop it with `gradle --stop`)'
    else if test -d ~/.gradle/daemon
        rm -rf ~/.gradle/daemon/*
    end

    printf '\nRemoving Gradle versions no project uses\n'
    if test -d ~/.gradle/wrapper/dists
        # Versions named in any gradle-wrapper.properties under $HOME, skipping
        # hidden directories and node_modules
        set -l used (find ~ -xdev \( -name 'node_modules' -o -name '.*' \) -prune -o \
            -path '*/gradle/wrapper/gradle-wrapper.properties' -print 2>/dev/null \
            | xargs -r grep -ho 'gradle-[0-9][0-9.]*-' | string replace -r '^gradle-(.*)-$' '$1' | sort -u)
        for dist in ~/.gradle/wrapper/dists/gradle-*
            set -l version (string replace -r '^gradle-(.*)-(bin|all)$' '$1' (basename $dist))
            if not contains -- $version $used
                echo "Removing Gradle $version"
                rm -rf $dist ~/.gradle/caches/$version
            end
        end
    end

    printf '\nRemoving JetBrains IntelliJServer workspace caches\n'
    if pgrep -f IntelliJServer >/dev/null
        echo 'Skipped: IntelliJServer is running'
    else if test -d ~/.cache/JetBrains/IntelliJServer/workspaces
        rm -rf ~/.cache/JetBrains/IntelliJServer/workspaces/*
    end

    if type -q docker
        printf '\nPruning unused Docker data\n'
        docker system prune
    end

    if type -q bun
        printf '\nCleaning Bun cache\n'
        bun pm cache rm
    end

    if type -q go
        printf '\nCleaning Go build and module caches\n'
        go clean -cache -modcache
    end

    if type -q pnpm
        printf '\nPruning pnpm store\n'
        pnpm store prune
    end

    printf '\nRemoving Shelly cache\n'
    rm -rf ~/.cache/Shelly

    if type -q trash-empty
        printf '\nEmptying trash\n'
        trash-empty
    end
end
