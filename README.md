<div align="center">
  
  <h1>💿 Byte-Level Continuous Reading AND The Possibility of Cached Data System</h1>
  <p><strong>Advanced optimization tool for optical drives and emulation performance.</strong></p>
</div>

<hr>

### 🚀 System Overview
This system, executed via **PowerShell**, keeps the optical drive spinning continuously until the user manually closes it. 

* **The Problem:** Standard optical drives suffer from a spin-up time delay that can otherwise exceed **three seconds** before the drive responds.
* **The Solution:** By maintaining active byte-level contact, this script facilitates **significantly faster access** to data stored on the discs and completely eliminates mechanical spin-up latency.
* **Future of the project:** I plan to dynamically load a portion of the data from the disks into RAM. I’ve made some progress on this (specifically regarding this function), but it’s still in the very early stages for the 2.xx branch time will tell how this actually turns out.

---

### ⚙️ Quick Start & Requirements

To ensure it works correctly, simply run the `.bat` file. This launches PowerShell within the CMD interface itself, avoiding the need to load the separate PowerShell user interface.

| Requirement | Description |
| :--- | :--- |
| **File Location** | Both the `.bat` and `.ps1` files **must be located together** in the same directory. |
| **Execution** | Run the `.bat` file directly (it handles the PowerShell environment automatically). |

---

### ⚠️ Disclaimer & Responsibility

<blockquote>
  <strong>Use this tool responsibly.</strong><br>
  I am not liable for any misuse that might cause damage to the unit. Although such damage is unlikely under normal hardware conditions, it is worth mentioning this point explicitly.
</blockquote>

---

### 🪵 Changelog

<details>
  <summary><strong>Click to expand version history</strong></summary>
  <br>

  * **v2.591 (Current)**
    * A "pulse" system along with a mechanism to bypass it has been added to the "experimental+" feature to ensure the drive continues to operate without interruption.
    * Identification of files corresponding to specific LBAs has been added to the main log, allowing you to see what is being loaded into RAM (this is still a work in progress, but I am making headway).
    * Improved log file.
    * New C# code added.
    * Several last minute bugs have been fixed.
  * **v2.574**
    * Critical bugs that prevented the selection of previously functional options thereby limiting their operation have been fixed.
    * Data is now being loaded into RAM; while the amount is currently small, it marks the beginning of the intended goal though there is still a long way to go (approximately 1–2 MB).
    * Several critical issues in the codebase have been resolved, and functions that were poorly implemented have been cleaned up, partially achieving the objective.
    * Optical drive acceleration.
    * Minor improvements for *NFS: Most Wanted*, resulting in a 10% performance boost.
    * We are returning to stable versions for the 2.xx branch! :)
  * **v2.570 (BETA)**
    * Some minor issues have been resolved.
    * Initial functionality for loading data into RAM has been implemented; it is still under development, but it is already functional a step forward.
    * There is still an ongoing issue where the system gets stuck in the "experimental+" mode, preventing users from exiting this option. This sometimes occurs due to a missing disk mapping (rest assured, this is scheduled to be fixed in the next update).
    * As some errors still persist in this version, it is being designated as a BETA release.
  * **v2.480**
    * Support for loading data into RAM is now being implemented. While this version represents progress toward that goal, the feature is not yet fully functional. Current capabilities include:
    * Recognition of the disk ID when accessing the 'sexpr+' function.
    * Partial recognition of the mapping file's location.
    * Full recognition of the LBAs recorded during the session; however, loading data into RAM is not yet functional in this version.
    * As this is an experimental version, you may encounter issues such as:
    * General functional failures, inability to access features that previously worked, or unexpected application crashes.
    * If you manage to use the 'experimental+' function, please note that your selected mappings may be erased by this update; please create a backup.
    * Some critical errors have been identified; these will be addressed in upcoming updates.
  * **v2.210 and v1.612 Legacy**
  * V2.210
    * Several improvements have been applied to the experimental feature.
    * A disk mapping system is now available that operates during use without impacting your game's performance.
    * Up to a 10% performance improvement in games that place a high demand on the optical disc drive (tested on a DVD drive using *Need for Speed: Most Wanted* a PS2 game emulated via PCSX2).
    * The C# programming language (using .NET) will be used more extensively to enhance these upcoming features.
    * The new logs for the disk mapping process can be found in the `Disc Rotation Tool LOGS/Disc_Mapping` folder; this is where you can access the maps generated when using the experimental option.
    * The system now continues to automatically populate new LBA (Logical Block Address) entries as they are discovered. This ensures that the disk map becomes more comprehensive with each use laying the groundwork for an upcoming feature that may help resolve disk related latency issues. Stay tuned for future updates!
    * Each disc is assigned a unique ID (which is also included within the internal mapping data of the generated file).
    * Various minor fixes.
 * V1.612 Legacy
    * New stable version V1.612
    * The real time disk data reading system has been fixed and improved, making the pulse-ignoring mechanism "smarter."
    * Several outstanding bugs have been resolved.
    * The logging system has been improved, providing more detailed information in the available log file.
    * Work is underway to enable right click access to this option.
    * --Please note that all these improvements apply exclusively to the LEGACY version.--
  * **v2.103**
    * First version of the 2.xx branch is now available.
    * Created a new experimental feature designed to capture LBA data from optical discs (CD/DVD/Blu-ray).
    * Added code written in .NET to support upcoming features for the tool.
    * Improved logging within the "Disc Rotation Tool LOGS" folder.
    * Initial data logging implemented, paving the way for the creation of a file that will eventually lead to LBA (Logical Block Address) records (to be available in future versions; an announcement will be made once implemented).
    * Experimental mode: EXPR-TRACKER and EXPR-CACHE have been added to the logging system to gather preliminary data a key step toward the primary objective of the 2.xx branch. Although this process may take some time, the goal is to track disk blocks, current read rates (Rate: 1.72 MB/s), and other relevant data. (Note: While part of this initial approach proved unfeasible and was subsequently changed, other elements were essential for capturing the disk's LBA data.) Below is an example of a log entry captured during testing: 05:01:03 - EXPR-TRACKER - [EXECUTING: pcsx2-qt] - Blocks: 880 sectors (2048b) - Rate: 1.72 MB/s | SCRIPT RAM TANK: 20.28 MB | EMULATOR PHYSICAL RAM: 936.23 MB | EMULATOR VIRTUAL RAM: 10,189.41 MB | TOTAL DVD DATA READ: 4.25 MB. Please note that some values ​​may appear unusually high; these are generally just typos and will be addressed in a future update.
    * More technical information can be found in the log file generated while in experimental mode.
  * **v1.536 (LEGACY)**
    * Automatic detection of CD, DVD, and Blu-ray optical drives has been added, completely eliminating the need to specify a drive letter; as soon as Windows detects the drive, the tool will identify it without any issues.
    * The disc detection system has been improved to operate automatically, without the need to press ENTER to continue.
    * The pulse system and other already-incorporated functions have been improved.
    * The remaining identified errors have been resolved.
    * This is the final version in the 1.xx branch before moving on to the 2.xx branch, which will arrive soon (once significant progress has been made on the third version of that branch).
  * **v1.467**
    * Excessive on-screen spam has been removed to provide a better experience when using the tool.
    * Some minor solutions
    * Code implemented by MartStartIV
  * **v1.457**
    * A disc detector has been added; this prevents the program from closing if the disc is missing and prompts you to insert one.
    * The log has been improved.
    * Some minor issues have been resolved.
    * Code implemented by MartStartIV
  * **v1.421**
    * A log tracking total weight limits has been added for users who wish to view the tool's activity history.
    * Pause and exit keys have been added to the interface and are displayed on-screen.
    * An issue causing a loop when activating the pause function has been resolved.
    * Minor fixes.
    * Code implemented by MartStartIV
  * **v1.399**
    * Pulse skipping precision has just been improved; testing shows virtually no video stuttering when using the supported PC emulators (PS1, PS2, PS3), while maintaining a steady data read rate.
    * System stability has been further improved.
    * Code implemented by MartStartIV
  * **v1.398**
    * The tool can now ignore pulses while reading real time data with its indicator.
    * The stability of the tool has been improved.
    * Code implemented by MartStartIV
  * **v1.305**
    * You can now switch to turbo mode without having to close the mini-program again.
    * You can activate or deactivate turbo mode instantly; the system will now emit a sound.
    * Code implemented by MartStartIV
  * **v1.102**
    * Added advanced support for specialized emulators (including RPCS3 adaptation).
  * **v1.101**
    * Compatibility with PPSSPP and improved stability were included.
</details>

### Notices

<details>
  <summary><strong>View project notices</strong></summary>
  <br>

  * **25-10-2026**
    * I am pleased to announce the launch of the new 2.xx branch, in which I aim to load a portion of data from optical discs (CD/DVD/Blu-ray) into RAM. The approach is dynamic grouping segments of the data and storing them as needed. If you are reading this, it means I have already made progress in the latest development version; I was quite excited to see that a small portion of the LBA (Logical Block Address) data was successfully stored in RAM (as confirmed by my tests). While it was only about 1–2 MB out of approximately 300 MB, it serves as a genuine starting point for this new approach—an improvement over my previous, less successful attempts. This will be available soon, as it is currently in the testing phase. I plan to release fully prepared versions, so I ask for your patience; it is a long and complex journey. However, if successful, this could potentially give this specific optical format a "second life." Stay tuned for further updates! :)
    * A new experimental feature has been introduced that handles the capture of LBA data from optical discs, while maintaining compatibility with pulse based signaling (including pulse skipping) to avoid performance issues. By integrating with .NET, this feature allows for better management and control of the optical drive. Look for further developments in upcoming stable releases—including this experimental mode and the forthcoming "experimental+" version (which will incorporate the features outlined in the 2.xx branch project). Stay tuned for future updates!
  * **15-10-2026**
    * For now, one more version from the 1.xx branch is set to be released very soon in addition to the one recently published and the reason for this will be explained in the next point.
    * In the second version of the 2.xx branch, the foundation has been laid for what could be described as the potential to eliminate disk latency. While this offers a promising path toward that goal, I will provide more details once the first version of the 2.xx branch which includes this experimental feature is released. I am currently still conducting tests on this second version of the 2.xx branch. The first version of the 2.xx branch will be available very soon, incorporating the full scope of what I have in mind; however, for practical reasons, it will be rolled out in stages. I am well aware that this will take time and that the implementation must be nearly perfect to achieve the desired performance. Consequently, the 2.xx branch may go through several iterations before the final objective is met. Looking ahead, if everything goes according to plan, the future 3.xx branch will focus on further optimizing what has been achieved provided, of course, that everything works out as intended! :)
  * **13-10-2026**
    * I would like to inform you that further versions within the 1.xx branch will be released, improving necessary functions for greater stability and adding additional features.
    * I have just started developing the 2.xx branch, aiming to take the tool to the next level and resolve an issue that affects the overall experience when reading data from a disk. When this development version is released, the new functionality will be in experimental mode so I can test what I intend to implement. It is quite a complex undertaking especially since I want to stick to PowerShell, which is the core objective so it will take some time if everything goes according to plan.
  
</details>
