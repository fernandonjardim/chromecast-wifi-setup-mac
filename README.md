# Chromecast Wi-Fi setup for Mac (1st gen, no Google Home)

Connects a first-generation Chromecast (model H2G2-42) to your Wi-Fi from a Mac, without the Google Home app.

- Full guide: [How to set up a 1st-gen Chromecast without Google Home](https://fernandojardim.com/projects/chromecast-wifi-setup-mac)
- Guia em português: [Como configurar um Chromecast de 1.ª geração sem o Google Home](https://fernandojardim.com/pt/projetos/chromecast-wifi-setup-mac)

There are two files that you double-click. There is nothing to install: they use only tools included with macOS.

- `Connect Chromecast.command` puts the Chromecast on your Wi-Fi.
- `Rename Chromecast.command` changes its name, if the Google Home app won't.

**Tested on:** the connect script worked on one real 1st-gen Chromecast, from an Apple silicon MacBook Air, in December 2026. The rename script has only been tested against a simulated Chromecast. Other models and Macs are untested.

## Before you start

- Plug in the Chromecast and factory reset it: hold its button for about 25 seconds.
- Wait for the TV to show the setup screen with a name like `ChromecastXXXX`.
- Use a 2.4 GHz Wi-Fi network. This model cannot see 5 GHz networks.
- Turn off any VPN on the Mac.

## How to use it

1. On this page, choose **Code > Download ZIP**, then unzip it.
2. On the Mac, join the `ChromecastXXXX` Wi-Fi network shown on the TV. It has no internet, which is normal.
3. Double-click `Connect Chromecast.command`. If macOS blocks it, go to **System Settings > Privacy & Security** and click **Open Anyway**.
4. Check that the name it shows matches the TV, and type `y`.
5. Pick your home network from the list and enter its password. Nothing appears as you type.
6. Put the Mac back on your home Wi-Fi. The script then looks for the Chromecast there.

If you change your router or Wi-Fi password later, reset the Chromecast and run it again.

## Rename the Chromecast

**Try the Google Home app first.** Once the Chromecast is on your Wi-Fi:

1. Put your phone on the same Wi-Fi and open Google Home.
2. Find the Chromecast and assign it to a room. This links it to your Google account.
3. Open the Chromecast and tap the gear icon, which appears only after step 2.
4. Change the device name and save.

**If that doesn't work,** use the script:

1. Put the Mac on the same Wi-Fi as the Chromecast.
2. Double-click `Rename Chromecast.command`.
3. Pick your Chromecast from the list and type the new name.

Some firmware may refuse this on your home network. If so, reset the Chromecast, join its `ChromecastXXXX` Wi-Fi, run the rename script, and then run `Connect Chromecast.command` again.

## Security

- The connect script contacts only the Chromecast's setup address (`192.168.255.249`), then does a local search for Cast devices.
- The rename script contacts that address and the Cast devices it finds on your network. It never asks for your Wi-Fi password.
- Neither script downloads or installs anything.
- Your Wi-Fi password is encrypted with the key the Chromecast provides. It is never saved on the Mac.
- **Known limit:** the scripts cannot prove that the device is really your Chromecast. A fake `ChromecastXXXX` network could capture your Wi-Fi password, so join only the exact name shown on your TV.

## How it works

In setup mode, the Chromecast accepts web requests on port 8443 (HTTPS), or 8008 (HTTP) on older firmware. The connect script:

1. reads the device name and public key from `/setup/eureka_info`
2. asks for nearby networks with `/setup/scan_wifi` and `/setup/scan_results`
3. encrypts the password (RSA, PKCS#1 v1.5) and sends it to `/setup/connect_wifi`
4. confirms with `/setup/save_wifi`

The rename script sends the new name to `/setup/set_eureka_info`.

Google does not document this interface, and it could stop working.

## Credits

The hard part, working out how the Chromecast's setup interface behaves, was done by other people. These scripts were written for macOS from what they published:

- [Broken Network](http://blog.brokennetwork.ca/2019/05/setting-up-google-chromecast-without.html): 2019 write-up of setting up a Chromecast without the Home app.
- [interfect](https://gist.github.com/interfect/5f68381d55658d334e2bc4619d796476): the `castanet.sh` script for Linux. It credits **@thorleifjaocbsen** for the password encryption, by way of the GHLocalApi project. It also shows the rename command.
- [rogueai](https://gist.github.com/rogueai/f1b370f7accb038abc88e1a996906105): the version of `castanet.sh` used as the reference for the request order and encryption.
- [rbrisita/Chromecast_H2G2-42](https://github.com/rbrisita/Chromecast_H2G2-42): setup scripts for this same model on Linux and Windows.
- [EMCOT](https://www.emcot.world/How_To_Connect_a_Gen_1_H2G2_42_Chromecast_Without_Google_Home): guide for the 1st-gen model, covering the ports used by old and new firmware.
- [powerstealth/chromecast-wifi-setup](https://github.com/powerstealth/chromecast-wifi-setup): a Python version, which also gives the setup address.

The macOS scripts were written with Claude (Anthropic) for Fernando Jardim.

## License

MIT, for the code in this repository. The projects above have their own terms.

Not affiliated with Google. Chromecast and Google Home are trademarks of Google LLC.
