# Reinstall a Raspberry Pi 4 over the network

EXAMPLE to adapt, not a finished kit guide. It puts a fresh Raspberry Pi OS onto the SD card of a Pi 4 that nobody pulls the card from: the Pi starts a temporary system from a second Linux machine, that system overwrites the card, and the Pi starts from the new card. [[Patterns#Reinstalling a Pi over the network]] says what to keep and what to adapt.

**The default stays a second card.** Flash a second card, swap it, keep the old one: that takes less time, opens nothing on the network and has a way back. This method has none after the write. Use it for a Pi that is hard to reach, or when no second card is at hand.

**What has run, and where.** The whole method ran once, by an owner with Claude, on one Raspberry Pi 4 Model B Rev 1.5 with a Debian 13 server. The three scripts here are that job's commands, rewritten: they ran on an emulated test system, not on a Pi. The section [What has run](#what-has-run-and-what-has-not) lists both. Say so to the owner before step 1.

## Not for

- A Pi within reach when a second card is there
- A Pi that is the home's only DNS server or runs anything else that must not fail: it is away for at least 15 minutes, and for good if a step goes wrong
- A Pi on Wi-Fi only: the boot chip starts from the wired network only
- A card that holds the only copy of something
- A network with devices or people you do not trust: for a short time the server hands out boot files to anyone who asks, and trusts the Pi's address alone
- An owner who cannot get to the Pi at all: a Pi that hangs still needs someone to cut its power, and a damaged boot chip needs a card put in by hand
- A Raspberry Pi 5, 3 or older, and a Pi that starts from USB or NVMe: other boot files, another boot chip, another target disk. Not tried

## What you need

- Raspberry Pi 4 with a current bootloader, on a cable, with a fixed address
- A second machine with Debian (13 ran) in the same network without a VLAN in between, always on during the job, with a fixed or reserved address, 15 GB free under `/srv`, and ports 69 (TFTP) and 2049 (NFS) unused. Port 111 may already be in use by `rpcbind`: that is fine
- SSH with keys and sudo on both, from the admin computer
- The official image's address and its published SHA-256, read by the owner from the Raspberry Pi download page
- `netboot.conf`, filled in from `netboot.conf.example`

## Ask the owner first

1. What is on the card that exists nowhere else? Compare the date of the newest backup with the last day of use and name the gap.
2. Does anything depend on this Pi: DNS, a cluster it leads (`docker node ls`), a share, a job on another machine? A cluster member leaves, or the leader is replaced, before step 5.
3. Which DNS server keeps running during the job? Never one on this Pi.
4. Password logins over SSH on the new system: on or off? (`SSH_PASSWORD_LOGIN`)
5. Who can cut the Pi's power if it hangs, and how long would that take?

## The order

Each step waits for the result of the one before. Three steps have a **Separate yes:** a general "go on" from earlier never covers them.

**1. Checks, read-only.** On the Pi: model and revision (`cat /proc/device-tree/model`), the bootloader's date (`rpi-eeprom-update`), the card's exact size in bytes (`lsblk -bdno NAME,SIZE | grep mmcblk`, one card only), `vcgencmd get_throttled` (must be `throttled=0x0`), wired link. On the server: free space, the two ports (`ss -lntu`), its address and how it is held. Note the card's bytes: the write script wants them.

**2. Save the old boot settings off the Pi.** `sudo rpi-eeprom-config` prints them. They go into the owner's notes, not onto the card that will be erased.

**3. Build on the server.** Copy the three scripts and `netboot.conf` to the server, then `sudo bash server-prepare.sh netboot.conf`. It downloads the image, compares its hash with the published one, builds the temporary system and the card image, and starts nothing. It ends with the image's size and SHA-256 and the temporary system's host key. Note all three on the admin computer.

**4. Serve.** `sudo bash server-serve.sh netboot.conf start`. Expect: one export, for the Pi's address alone, and TFTP on the server's address alone. Test from the Pi while its old system still runs: fetch `config.txt` over TFTP and compare its hash with the server's copy, and mount the export read-only once (`sudo mount -t nfs -o ro,vers=3,nolock,tcp <server address>:/srv/netboot/root <empty folder>`, then `cat <empty folder>/etc/hostname` and unmount). The old system stays usable; from the next step on, temporary update files are added to its boot partition.

**5. Change the boot chip and start from the network. Separate yes.** Say before the yes: this writes the Pi's boot chip. On a Pi 4 an interrupted write has no automatic way back (the second copy that protects a Pi 5 does not exist here), and the recovery needs a card put into the Pi by hand. Do not cut the power until the Pi is back. Applying the settings can also install a newer bootloader.

```bash
# on the Pi, old system: network first, then the card, with fixed addresses and no DHCP
sudo rpi-eeprom-config > ~/bootconf-old.txt
sed -e '${/^$/d}' ~/bootconf-old.txt | grep -vE '^(BOOT_ORDER|TFTP_IP|CLIENT_IP|SUBNET)=' > ~/bootconf-new.txt
printf 'BOOT_ORDER=0xf12\nTFTP_IP=<server address>\nCLIENT_IP=<Pi address>\nSUBNET=<network mask in dotted form>\n' >> ~/bootconf-new.txt
diff -u ~/bootconf-old.txt ~/bootconf-new.txt
```

Show the difference, get the yes, then:

```bash
# on the Pi, old system
sudo rpi-eeprom-config --apply ~/bootconf-new.txt && sudo reboot
```

Expect SSH on the temporary system within 5 minutes (39 seconds in the job). Log in with a separate known-hosts file and compare the host key with the one from step 3. If the old system comes back instead, the network start failed and nothing is lost: read the server's log (`journalctl -u tftpd-hpa`) before trying again.

**6. Last check, on the temporary system.** Copy `write-card.sh` to the Pi and run it without `--erase`, with the four values from outside: the temporary host name, the card's bytes from step 1, image size and hash from step 3. Expect `CHECKS PASSED, nothing written`.

*Offer, not tested:* the old card can be saved to the server first, while the Pi runs from the network, if the server has room for the whole card: `sudo dd if=/dev/mmcblk0 of=/srv/old-card.img bs=4M status=progress` on the temporary system (the file then lies under `/srv/netboot/root/srv` on the server). Nobody has run this or restored from such a file.

**7. Write the card. Separate yes.** Say before the yes: this erases the card, there is no way back, and the old system is gone. Then the same command with `--erase`, started so that a lost SSH connection does not stop it:

```bash
# on the Pi, temporary system; fill in the four values
sudo systemd-run --unit=card-write --collect -p StandardOutput=file:$HOME/write.log -p StandardError=file:$HOME/write.log bash $HOME/write-card.sh --host <temporary host name> --card-bytes <card bytes> --image-bytes <image bytes> --sha256 <image SHA-256> --erase
```

Read `~/write.log` until it ends. Expect `VERIFIED`. After `ABORT` do not restart the Pi: it would not start from that card. The temporary system keeps running; look at the card from there.

**8. First start from the card.** On the server `sudo bash server-serve.sh netboot.conf tftp-off`, so the Pi finds no network system and moves on to the card. Then `sudo reboot` on the Pi. Expect 4 to 5 minutes without any sign of life, not even a ping (resizing and the first-start settings); do not cut the power before 10 minutes. The host key is new: replace only this Pi's entry in `known_hosts`. Check: `findmnt -no SOURCE /` names the card, `cloud-init status --long` shows no error (`degraded` with an empty error list was seen once and had no effect), names resolve, the clock is right, `systemctl --failed` is empty.

**9. Finish. The boot chip again: Separate yes** (the same warning as in step 5).

- Update the new system, then put the saved boot settings from step 2 back (`sudo rpi-eeprom-config --apply <file with the old settings>`), so the card is first again and the server's address is gone from the boot chip, and restart once. Check with `sudo rpi-eeprom-config`: no `TFTP_IP`, `CLIENT_IP` or `SUBNET` line unless the old settings had one.
- The owner sets a password in their own terminal: `ssh -t <Pi> sudo passwd <user name>`. Then sudo without a password ends: after a second session has shown that `sudo` works with the password, remove the rule the first start wrote (`/etc/sudoers.d/90-cloud-init-users`) and test from a new session that `sudo -k; sudo -n true` fails.
- A key that was added only for this job comes out of `~/.ssh/authorized_keys` and out of `/boot/firmware/user-data`. Test that a login with it is refused.
- On the server: `sudo bash server-serve.sh netboot.conf stop`, then `remove`. It takes away only what the job installed. Check that nothing listens on port 69.
- On the admin computer: the filled-in `netboot.conf` and the saved settings hold real addresses. They belong in the notes or in the Trash, the owner decides.
- Notes: the new system, the bootloader's new date, and one line in Decisions.

## What has run, and what has not

**Once, on a Raspberry Pi 4 Model B Rev 1.5** (4 GB, SD card, bootloader of 2026-09 before and 2026-11 after; from Raspberry Pi OS on Debian 12 to Raspberry Pi OS Lite 64-bit on Debian 13; server Debian 13 on amd64; router not involved), by an owner with Claude, with the job's own commands: the network start with fixed addresses and no DHCP, the root file system over NFS version 3, the write with read-back at the first attempt, the Pi moving on to the card with TFTP stopped, the first start with user, key, fixed address and time zone applied, the card's file system grown to full size. 61 minutes in all, 34 of them work.

**On an emulated test system, by the kit's maintainer** (Debian 13 for 64-bit ARM under QEMU, not a Pi; see the README of the release for the list): the three scripts as they are here. That is where "the scripts work" comes from; "a Pi starts from them" comes only from the job above, whose commands differ in form.

**Not run by anyone:**

- These scripts on a real Pi and against a real Raspberry Pi OS image
- The boot settings as step 5 builds them: it takes existing `BOOT_ORDER`, `TFTP_IP`, `CLIENT_IP` and `SUBNET` lines out before adding the new ones; the job appended its four lines to the old settings
- Two changes to the job's order. The login shell of the temporary system's user is set during the build here; in the job the first login was refused ("This account is currently not available") and the line was applied afterwards. And the job switched the server side off while finishing and removed it at the end; stopping it right after step 8 would be tighter
- Putting the old boot settings back in step 9 (the job kept the network as second choice and left the three address lines in), and ending sudo without a password (the job kept it)
- Saving the old card first; a second write after a failed read-back on a real card; the abort after two
- Falling back to the old system when the network start fails; a server that is off or hangs mid-start; a power cut while the boot chip is written
- Any other board, a server that is not Debian or runs on ARM, a router that answers network-start requests itself

## What is open while it runs

| What | For whom | Until |
|---|---|---|
| Boot files over TFTP, read-only, port 69/UDP on the server's address | every device that reaches the server | `tftp-off` in step 8 |
| The temporary system and the card image over NFS, writable as root, port 2049/TCP | the Pi's address alone; the port itself is open | `stop` in step 9 |
| Sudo without a password and the key on the new system | whoever holds the key | the end of step 9 |

The boot folder holds no keys, passwords or user data. The NFS folder holds the temporary system's private host keys, the public SSH keys and the image. NFS trusts the address: a device that takes over the Pi's address could change the image, which is why the write script compares it with a hash that never lay on the server. TFTP has no protection against another machine answering in the server's place. Nothing is opened to the internet and no DHCP server runs.

Sources: Raspberry Pi documentation, "Raspberry Pi bootloader configuration" (`BOOT_ORDER` is read from right to left, `0x1` card, `0x2` network; with `TFTP_IP`, `CLIENT_IP` and `SUBNET` set, DHCP is skipped; files are taken from the top of the TFTP folder when no folder for the serial number holds `start4.elf`), "Network booting" (wired only), "Raspberry Pi boot EEPROM" (`rpi-eeprom-config --apply` under "Applying a saved configuration"; the A/B update that survives a power cut is for the Pi 5 family only), as of 2026-12-15.
