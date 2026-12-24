[![Docker Image CI](https://github.com/andy5995/slackware-container/actions/workflows/docker.yml/badge.svg)](https://github.com/andy5995/slackware-container/actions/workflows/docker.yml)

# slackware-container

Unofficial build scripts for a [slackware](http://www.slackware.com/)
container image

## Note

This repository was forked from
[vbatts/slackware-container](https://github.com/vbatts/slackware-container/)
at
[fork-point](https://github.com/andy5995/slackware-container/tree/fork-point).

The image is pushed to [Docker Hub at
andy5995/slackware](https://hub.docker.com/r/andy5995/slackware).

This is a [template
repository](https://docs.github.com/en/repositories/creating-and-managing-repositories/creating-a-repository-from-a-template).
If you create a repo from this template and want to push directly to your
Docker Hub account, follow the [instructions for creating an access
token](https://docs.docker.com/security/access-tokens/personal-access-tokens/).
Then add these repository secrets, which `.github/workflows/docker.yml` uses:

* `DOCKER_HUB_USERNAME`
* `DOCKER_HUB_ACCESS_TOKEN`

## Pull

To pull the image without building:

    docker pull andy5995/slackware:15.0
    docker pull andy5995/slackware:current

To run the image, see the various options in the [Docker
documentation](https://docs.docker.com/engine/reference/commandline/run/).

## Podman

If you use Podman instead of Docker, see the [Podman
documentation](https://docs.podman.io/en/latest/Reference.html).

## Build

Currently, using the installer bootstrap, the included `mktar.sh` script can
create an ultra-minimal slackware filesystem. It includes `pkgtools` and
`slackpkg`, but no compiler or other build tools.

Note: sudo is required because the script uses
[chroot](https://en.wikipedia.org/wiki/Chroot) and mounts filesystems.
Downloaded files are stored in /tmp.

The script needs `curl`, `cpio`, `file`, `gpg` and `xz`. It uses `gpg` to check
that the downloads match Slackware's signed checksums.

To build the latest stable version (15.0):

    sudo ./mktar.sh

For 'current':

    sudo RELEASE=slackware64-current ./mktar.sh

A tar file will be created which contains the Slackware filesystem. To create
the docker image, use:

    docker build --build-arg RELEASE=<release> -t <name:tag> .

## Related Projects

* [aclemons/slackware-dockerfiles](https://github.com/aclemons/slackware-dockerfiles/) - Unofficial Slackware Linux Docker Images

## Contributing

Open an issue before starting a pull request. Please use the [GitHub
flow](https://docs.github.com/en/get-started/quickstart/github-flow).
Individual pull requests should only contain related changes. Making many
unrelated changes in one PR will often cause a delay in having it reviewed and
merged.
