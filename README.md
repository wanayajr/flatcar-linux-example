# Table of Contents

- [Table of Contents](#table-of-contents)
- [Flatcar Overview](#flatcar-overview)
- [Installing on Proxmox](#installing-on-proxmox)
  - [Creating the VM](#creating-the-vm)
  - [Configuring the VM](#configuring-the-vm)
    - [Configuring the VM with OpenStack-style cloud-init config](#configuring-the-vm-with-openstack-style-cloud-init-config)
    - [Configuring the VM using Ignition](#configuring-the-vm-using-ignition)
    - [Setting Ignition File](#setting-ignition-file)
- [Using this Repository](#using-this-repository)
- [Other Customizations](#other-customizations)

# Flatcar Overview

Flatcar Container Linux is a container optimized OS that ships a minimal OS image, which includes only the tools needed to run containers. The OS is shipped through an immutable filesystem and includes automatic atomic updates.[^1]

# Installing on Proxmox

Flatcar Linux has a nice section describing instructions on installing on Proxmox that I'll be mostly copying from for the following sections.[^2]

## Creating the VM

In the Proxmox shell:

```sh
# Get the stable release img.
wget https://stable.release.flatcar-linux.net/amd64-usr/current/flatcar_production_proxmoxve_image.img

# Proxmox VE graphical UI only supports ISO images, but the Flatcar image is in qcow2 format.
# In order to create a VM with our image, we’ll need to use the command line on the Proxmox host.

VM_ID=113
VM_NAME="flatcar"
#MAC="BC:24:11:C7:91:D4"
MAC="BC:24:11:C7:91:D5"

# Create the vm and import the image to it's disk.
qm create $VM_ID --cores 2 --memory 4096 --net0 "virtio,bridge=vmbr0" --ipconfig0 "ip=dhcp"
qm disk import $VM_ID flatcar_production_proxmoxve_image.img local-lvm

# Tell the VM to boot from the imported image.
qm set $VM_ID --scsi0 local-lvm:vm-$VM_ID-disk-0
qm set $VM_ID --boot order=scsi0

# Create the cloud-init CD-ROM drive which activates the cloud-init options for the VM.
# This is required for using ignition config as well.
qm set $VM_ID --ide2 local-lvm:cloudinit

# Rename VM something other than ID.
qm set $VM_ID --name $VM_NAME

# In my configuration, MAC is important to set IP and determine the VMs capability in my network. I set it here for reusability.
qm set $VM_ID --net0 virtio=$MAC,bridge=vmbr0

# By default, Proxmox creates a kvm64 CPU. We set it to host for quality of life settings (like the capacity to install homebrew)
qm set $VM_ID -cpu host

# We're also using an SSD. Let's enable discard for better SSD performance.
# Ensure jq is installed, if it isn't already.
apt install jq -y

NODE_NAME=$(pvesh get /cluster/resources --type node --output-format json | jq --raw-output ".[].node")
SCSI_CONFIG=$(pvesh get /nodes/$NODE_NAME/qemu/$VM_ID/config --output-format json | jq -r '.scsi0')
qm set $VM_ID --scsi0 $SCSI_CONFIG,discard=on
```

## Configuring the VM

Proxmox installation offers two options for configuring the virtual machine.

### Configuring the VM with OpenStack-style cloud-init config

Our VM can be booted as-is, however we might want to add a cloud-init configuration (otherwise we get a "blank" Flatcar VM).

Select the VM, then go to `Hardware` and click `Add > CloudInit Drive`. You can then edit the config from the Cloud-Init tab.

What is supported:

- Setting hostname
- Writing SSH keys
- Writing network configuration

Once complete, start the VM.

### Configuring the VM using Ignition

> [!important]
> Ignition configuration uses the same user-data file than the cloud-init config.
> This means that **you cannot use both Ignition config and regular cloud-init**. When setting up an Ignition config, expect the cloud-init services to fail during boot (this is harmless).

Proxmox VE graphical interface does not support setting a custom user-data file. You’ll need to use the command line to achieve this.

First of all we need to write the Ignition config as as snippet. Snippets are located at `/var/lib/vz/snippets` on the hypervisor. Write a file named user-data containing your Ignition config. Here is an example:

```sh
# We view an example of a snippet ignition file.
cat /var/lib/vz/snippets/user-data
```
We see the ignition file:

```json
{
  "ignition": { "version": "3.0.0" },
  "storage": {
    "files": [{
      "path": "/etc/someconfig",
      "mode": 420,
      "contents": { "source": "data:,example%20file%0A" }
    }]
  },
  "passwd": {
    "users": [
      {
        "name": "core",
        "sshAuthorizedKeys": [
          "ssh-ed25519 your-public-ssh-key"
        ]
      }
    ]
  }
}
```

Finally, tell the VM to use this file as user-data :

```sh
qm set $VM_ID --cicustom "user=local:snippets/user-data"
```

### Setting Ignition File

Using the above as a reference, we can set our own ignition file.

```sh
# Make the snippets directory, if it's not already there.
mkdir -p /var/lib/vz/snippets
cd /var/lib/vz/snippets

# Make the user-data cloud-init file.
# This is going to contain the ignition data.
nano flatcar.ign

# Paste the ignition data into the file and save.

# Set the VM to use this as the user-data cloud-init file
qm set $VM_ID --cicustom "user=local:snippets/flatcar.ign"
```

Start the VM and watch the configuration take place.

# Using this Repository

In this repository, you'll find two different butane files: `flatcar.bu` and `flatcar_simple.bu`. You will also find a `justfile` with some simple commands. Here's a quick description of each:

- `flatcar_simple.bu`:
  - My first attempt at creating a basic butane file. You will find public SSH key assignments, directory creation, and a basic update strategy.
- `flatcar.bu`:
  - An extension of `flatcar_simple.bu`. This adds basic SSH hardening, an SSH modification to account for Bitwarden's current awful SSH key handling (it literally tries them all which causes authentication failures), and a flatcar-blessed way to install docker-compose to the system using Systemd-sysext.
- `justfile`:
  - A file for just. Has commands for butane.

Ensure you have access to butane. You can take a peak at the commands in the `justfile` for hints on how to transpile a butane file to an ignition file. I would recommend installing both with homebrew for ease of use:

```sh
brew install just butane
```

Using the `justfile` is easy:

```sh
# Run in directory to see all available commands.
just

# Transpiles `flatcar.bu` to `flatcar.ign`.
just flatcar-ignite

# Transpiles `flatcar.bu` to `whatever.ign`.
just flatcar-ignite whatever.ign

# Transpiles `flatcar_simple.bu` to `simple.ign`.
just custom flatcar_simple.bu simple.ign
```

Any of these approaches will give you an ignition file for use in [Setting Ignition File](#setting-ignition-file).

# Other Customizations

Flatcar does not come with a package manager, _**but**_ you can install homebrew!

```sh
# Install homebrew from brew.sh
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"

# Install packages...
brew install rg nano docker-compose rclone
```

This provides you with any additional tools in a self-contained environment.

---

[^1]: [Flatcar Container Linux | Flatcar Container Linux](https://www.flatcar.org/docs/latest/)

[^2]: [Running Flatcar Container Linux on Proxmox VE](https://www.flatcar.org/docs/latest/installing/community-platforms/proxmoxve/)
