---
author:
  name: "Pablo"
date: 2026-12-16
enableComments: true
draft: false
linktitle: Containers on your Mac
title: Containers on your Mac
cover: /media/blog/2026/12/16_containers-in-your-mac/robot-painting-opt-2.jpeg
coverAlt: A Docker-inspired shipping port, with stacked containers, cargo ships and industrial cranes.
coverCaption: A Docker-inspired shipping port, with stacked containers, cargo ships and industrial cranes.
type:
- blog
- blogs
weight: 10
aliases:
- /blog/containers-in-your-mac
categories:
- Tooling
- Linux
tags:
- containers
- docker
- podman
- apple-container
- macos
- zsh
---

  > DOCKER(1)
  >
  > docker - Docker image and container command line interface

Hello there!

Most containers I run on my Mac live for less than a minute. A Python shell on a version I don't have installed, a test suite in a clean image, a script I don't trust enough to run on my own machine. For years each of those went through one shared Linux VM, sized up front for my heaviest workload and still running long after the job was done. These days they run on Apple's own [container runtime](https://github.com/apple/container), with a small zsh function wrapper on top so I can keep typing `docker` commands. The setup is in the [README](https://github.com/dsapab/wizardly-snippets/tree/main/docker#run-docker-commands-on-apple-container).

This is a fairly new Apple project, and we will need to see how it evolves. For now, it has been working great for me. This post covers some more details and inner workings. If you just want to use the tool, you can go directly to the [GitHub repo](https://github.com/dsapab/wizardly-snippets/tree/main/docker#run-docker-commands-on-apple-container).

## Containers and macOS

Containers are a Linux kernel feature. A container is an ordinary process that the kernel lies to. Namespaces give it a private view of process IDs, mounts, network interfaces, hostname and users. The `cgroups v2` caps how much CPU, memory and I/O it can take, and a `seccomp` filter decides which system calls it may make. There's no "container" object anywhere in the Linux kernel, only those primitives, and runc stitches them together.

The macOS kernel, XNU, has none of them. It also loads Mach-O binaries instead of ELF and speaks a different system call ABI, so a Linux image can't run on macOS natively. Every tool that runs Linux containers on a Mac boots a real Linux kernel in a VM and runs your containers inside it. Docker Desktop does it, and so do Podman, Colima and Apple container. What changes between them is how many VMs there are, how long they live, who maintains them, and which licence you accept to use them.

## How a Mac runs a VM

Apple silicon ships ARM's virtualisation extensions. [EL2](https://support.arm.com/documentation/102412/0103/Privilege-and-Exception-levels/Exception-levels) is the exception level a hypervisor runs at, and stage-2 page tables map guest physical memory onto host memory. A guest kernel runs on the real cores at (near) native speed and only traps out to the hypervisor on privileged operations. Apple exposes that hardware through two frameworks, one stacked on the other.

The `Hypervisor.framework` is the low-level one and gives you vCPUs, lets you map memory into the guest and hands control back to you on every VM exit. Firmware, disks, a network card and a console are up to you to create, in user space. QEMU uses it with `-accel hvf`. So does libkrun, through `krunkit`, which Podman 6 made its default machine provider on Apple silicon. Docker VMM, Docker's own hypervisor, has to sit there too, because Hypervisor.framework is the only public way to reach the hardware.

The `Virtualization.framework` sits on top and is a complete virtual machine monitor (VMM). You describe a VM in Swift and Apple supplies the devices, all paravirtualised: block storage, networking through vmnet, virtiofs for shared folders, [vsock](https://man7.org/linux/man-pages/man7/vsock.7.html) for host-to-guest sockets, memory management, and a Rosetta share that runs x86-64 Linux binaries inside an arm64 guest. Apple container is built on it, and so are Docker Desktop's Apple Virtualization backend, Lima and Colima (in vz mode).

{{< figure src="/media/blog/2026/12/16_containers-in-your-mac/mac-virtualisation-stack.svg" alt="The virtualisation stack on a Mac. Apple silicon, then XNU, then Hypervisor.framework. Apple container, Docker Desktop, Lima, Colima, Podman applehv, UTM and Tart use Virtualization.framework on top of it. QEMU, libkrun and Docker VMM bring their own device model and call Hypervisor.framework directly." caption="Apple's VMM on the left, bring-your-own on the right. Both end at Hypervisor.framework." class="center" >}}

Neither layer is faster in principle, since both run the guest on the same extensions. They differ in who owns the device model. Writing your own, as Docker and libkrun do, lets you tune file sharing and memory reclaim for container workloads. Using Apple's gets you Rosetta and a VMM that Apple ships with every macOS release.

## Alternatives we have

Generally, Docker Desktop is the default answer, and it works well. I found it heavy and resource hungry for day-to-day use, though, and I don't want a full desktop app running so I can play with Python for two minutes. It runs one shared VM that you size up front, every container shares its kernel, and the VM outlives every job you run in it. Docker VMM, Docker's newer backend, now hands idle memory back to macOS, which takes away my oldest complaint, but the VM itself stays booted.

In terms of the licence, Docker Desktop needs a paid plan once a company passes 250 employees or $10 million in revenue (at the time of writing), so on a work laptop you may find it blocked or subject to approvals. Apple container, Podman and Colima are all open source, so none of that applies to them.

When I need the full feature set, I use [Podman](https://podman.io). It's open source (Apache 2.0), backed by Red Hat and a CNCF Sandbox project since January 2025. It takes Docker's commands and flags as they are, and `podman compose` handles multi-service stacks. It still needs a VM (`podman machine`), but I only start it when I need it.

[Colima](https://github.com/abiosoft/colima) and [OrbStack](https://orbstack.dev) are also worth knowing. Colima is MIT licensed and runs the real Docker Engine in a small VM, though the project is quite small. OrbStack may be the easiest of the lot, but it's free for personal use only, so on a work laptop it puts you back in the same licence conversation as Docker Desktop.

Then there's [Apple container](https://github.com/apple/container), which Apple open sourced (Apache 2.0) at WWDC 2025. It's a Swift CLI on top of [Containerization](https://github.com/apple/containerization), Apple's Swift package for running Linux containers on `Virtualization.framework`. It's OCI compliant, so images from Docker Hub, GHCR or ECR run as they are, and your Dockerfiles build unchanged.

## One VM per container

Every container gets its own micro VM. The `container run` command boots a minimal Linux kernel. The command `container system start` offers to download it the first time. The `PID 1` in the VM is `vminitd` ([ref](https://github.com/apple/containerization/tree/main/vminitd)), a small, statically linked init system written in Swift that takes orders from the host as gRPC over [vsock](https://man7.org/linux/man-pages/man7/vsock.7.html). The image itself is unpacked into an ext4 filesystem and attached as a [virtio](https://docs.kernel.org/driver-api/virtio/virtio.html) block device, so `mount` inside the container shows `/dev/vdb on / type ext4`.

Inside that VM, a container is still a container. Run `cat /proc/1/comm` in one and you get your own process, not `vminitd`, because the workload sits in its own PID namespace. So there are two walls separating whatever code is running within the container from the macOS host. The inner one is the usual namespaces, cgroups and seccomp filter, enforced by the guest kernel. The outer one is the VM, enforced by Apple's hypervisor.

That minimises the damage a kernel bug escape can cause. Namespaces are only as strong as the kernel behind them, and most container escapes are kernel bugs. [Dirty Pipe](https://dirtypipe.cm4all.com) (CVE-2022-0847) let any unprivileged process write into the page cache of files it could only read, and on a shared kernel, that page cache is shared by every container. Run the same exploit inside a micro VM and you get root on a kernel that serves exactly one container, with its own page cache and its own copy of the image. Reaching macOS or a neighbour requires a second, separate bug in the VMM, and the VMM exposes a few virtio devices to the guest, not a whole system call table.

This paradigm is not Apple's invention. [Firecracker](https://firecracker-microvm.github.io) is the micro VM monitor AWS built for [Lambda and Fargate](https://aws.amazon.com/blogs/aws/firecracker-lightweight-virtualization-for-serverless-computing/), with the same functionality and concepts in mind. Firecracker is used by thousands and thousands of AWS customers. [Kata Containers](https://katacontainers.io) brings the same model to Kubernetes. You choose it per pod with a RuntimeClass, and the pod behaves like any other while running in its own VM. When `container system start` offers to download a default kernel, it fetches one from a Kata Containers release, so even Apple is using Kata's kernel for running its micro VMs (at the time of writing). Run `container system property list` and the `[kernel]` section shows the exact release URL it came from.

By default, that VM sees nothing of your Mac. A fresh `container run` gets the image's own root filesystem and that's it, and `mount` inside it shows no virtiofs share at all. Every bridge to the host is opt-in. `--volume` or `--mount` shares a folder ([Mounts and volumes](https://github.com/apple/container/blob/main/docs/volumes.md)), and `--ssh` forwards your SSH agent ([Host integration](https://github.com/apple/container/blob/main/docs/host-integration.md)).

The VM only guards what you leave outside it, though. Mount your home directory with `-v ~:/home/me` and a hostile script can read your SSH keys without escaping anything. For the "script I don't trust" case, mount only the folder it needs, read-only if you can.

{{< figure src="/media/blog/2026/12/16_containers-in-your-mac/shared-vm-vs-vm-per-container.svg" alt="Left, one shared Linux VM with three containers on one kernel, where a kernel exploit reaches every container. Right, three micro VMs, each with its own container, vminitd, Linux kernel and ext4 root filesystem, where a kernel exploit stays in one VM." caption="Same containers, different blast radius." class="center" >}}

Beyond isolation, you stop sizing anything up front. Each VM gets the defaults from `container system property list` (4 CPUs and 1 GB on mine), or whatever you pass with `--cpus` and `--memory`. A full `container run --rm alpine true`, boot to teardown, took 0.5 to 0.7 seconds across three runs on my Mac. Each VM also gets its own IP from vmnet, so `http://<ip>:8000` works without publishing a port.

You pay for it with a kernel per container, which means no shared page cache and no shared kernel memory. An Alpine container doing nothing but `sleep` took about 370 MB of resident memory on my Mac, so ten at once would likely cost more than one shared VM. Memory goes back to macOS when a container stops, but not while it runs, because the VM keeps pages the guest has freed. A long-running, memory-hungry container holds its peak until you restart it. The image builder is an exception too. It keeps its own VM up after a build until you run `container builder stop`. For one or two short jobs at a time, the trade is easily worth it.

There are some important gaps in this ecosystem as well. There's no Compose and no `/var/run/docker.sock`, so out of the box it rules out Testcontainers, VS Code Dev Containers and `docker.from_env()` from the Python SDK.

Apple container officially needs Apple silicon and macOS 26 or later. It runs on macOS 15, but containers there can't reach each other and the maintainers won't fix bugs that only show up on 15. If your day revolves around a 6-service Compose file, it's the wrong tool. I use it for isolated commands and tests: pull an image, run something in a confined environment, throw it away.

## Container machines

Apple container has a second mode that goes the other way. The `container machine` command gives you a persistent Linux environment for daily work, in the spirit of WSL on Windows:

```bash
container machine create ubuntu:latest --name dev
container machine run -n dev
```

A machine runs the image's own init, so `systemctl start postgresql` works on a systemd image. It creates a user with your macOS name and mounts your home directory read-write at the same path, so `/Users/pablo` exists on both sides. Run `container machine run` from inside a repo and the Linux shell opens in that same directory. Edit on the Mac, build and test on Linux, no copy step in between. One machine per distro makes checking a script on Alpine, Debian and Ubuntu easy.

It gives up most of the isolation described above, and [Apple's docs](https://github.com/apple/container/blob/main/docs/container-machine.md) say so in a warning box. Besides the home mount, a machine forwards your SSH agent, runs with every Linux capability and sets up passwordless sudo. Treat it like a program running on your Mac, and only build one from images you trust. If you want the convenience without the write access, create it with `--home-mount ro` or `--home-mount none`.

## Small script for 'docker-like' commands

The catch here is the CLI and the commands. Many commands match Docker's, but 12 don't. `docker ps` is `container ls`, `docker images` is `container image ls`, `docker push` is `container image push`. After years of typing `docker`, I'm not retraining my fingers, and I didn't want to rewrite every snippet in my repos either.

An alias can't fix that, as `alias docker=container` only swaps the first word, so `docker ps` becomes `container ps` and fails. So I wrote a zsh function called `docker` that translates those 12 commands and passes everything else straight through, flags included. You keep typing `docker run`, `docker build` and `docker push`, and Apple's runtime does the work.

Most of the effort went into routing. One variable, `DOCKER_BACKEND`, decides where each call goes, and it's read on every call, so changing it takes effect straight away. `container` always goes to Apple container, `podman` always goes to Podman, and `docker` (the default) leaves the real Docker CLI untouched. The one I use is `auto`. If the Docker CLI is installed and a real Docker daemon answers, the command goes there. Otherwise, it goes to Apple container. It finds the daemon the way the Docker CLI does, checking `$DOCKER_HOST`, then the active `docker context`, then `/var/run/docker.sock`. It also connects to the socket instead of trusting that the file exists, because a socket file can outlive the daemon that made it. That check uses zsh's built-in `zsocket`, so there's no subprocess, and it takes well under a millisecond.

Compose needed its own path, since Apple container has none. On `auto`, `docker compose` goes to a running Docker daemon if there is one, then to `podman compose` if Podman is installed, and failing both to the real Docker CLI so you get Docker's own error. My machine has Podman installed and no Docker daemon, so single containers land on Apple container and Compose stacks land on Podman. I never flip anything and it works transparently. The split shows when you go looking for a stack, though. `docker ps` goes to Apple container and lists none of Podman's containers, so use `podman ps`, or `docker compose ps`, which takes the same route as `up`.

Watch out for `podman-mac-helper`. If you install it, it links `/var/run/docker.sock` to Podman, `auto` sees a live daemon, and every `docker` command goes to Podman while its VM is up. Skip the helper, or set `DOCKER_BACKEND=podman` when that is what you want.

I kept it boring on purpose. It ships switched off, so sourcing the file changes nothing until you set the variable. The function only exists if Apple container or Podman is installed. And `command docker ...` skips it whenever you want the real binary.

## How to use it

You need an Apple silicon Mac on macOS 26 or later. I've tested it on macOS 27 with `container` 1.7.1. Install Apple container and start its service, saying yes when it offers a default kernel:

```bash
brew install container
container system start
```

If you use my [zsh setup](/blog/zsh), the shim is already there. Turn it on in `~/.zsh/config.zsh`:

```zsh
DOCKER_BACKEND=auto
```

If you don't, download [`docker.zsh`](https://github.com/dsapab/wizardly-snippets/blob/main/zsh-setup/.zsh/docker.zsh) to `~/.zsh/` and open it before you source it. The header comment lists every option and every translated command. Then add the variable and the `source` line to `~/.zshrc`, in that order, and reload with `exec zsh`.

Check zsh sees a function, then get a Python prompt from Docker Hub:

```bash
whence -w docker
docker run -it --rm docker.io/library/python:3.12 python
```

One trap if you deploy to x86 servers! Apple container builds default to `arm64` on Apple silicon, so pass `--platform linux/amd64` to `docker build`, or native Python wheels will blow up in prod.

For multi-service stacks, install Podman with `brew install podman docker-compose`, then run `podman machine init && podman machine start` once. After a reboot, `podman machine start` is enough, and `docker compose` finds it on its own.

The one piece I haven't solved is VS Code Dev Containers. They want a Docker socket, and Apple container doesn't have one. Pointing them at Podman works sometimes, but not reliably enough for me to recommend. The [socktainer](https://github.com/socktainer/socktainer) project is next on my list to try.

Go read the [README](https://github.com/dsapab/wizardly-snippets/tree/main/docker#run-docker-commands-on-apple-container) for the full backend table, the Colima and OrbStack setups, and the ECR workflow that runs through the shim without a single edit.

P.
