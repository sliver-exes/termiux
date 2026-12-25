# Bundled terminal fonts

Bundled in the APK (Regular and Bold; JetBrains Mono also Medium and SemiBold for the UI labels; about 2.4 MB). Nothing is downloaded
at runtime. Files are unmodified originals.

| Font | Version | Licence | Source | Licence file |
|---|---|---|---|---|
| Ubuntu Mono (default) | google/fonts `main` | Ubuntu Font Licence 1.0 | https://github.com/google/fonts/tree/main/ufl/ubuntumono | LICENSE-UbuntuMono-UFL.txt |
| JetBrains Mono | 2.304 | SIL OFL 1.1 | https://github.com/JetBrains/JetBrainsMono/releases/download/v2.304/JetBrainsMono-2.304.zip | LICENSE-JetBrainsMono-OFL.txt |
| Fira Code | 6.2 | SIL OFL 1.1 | https://github.com/tonsky/FiraCode/releases/download/6.2/Fira_Code_v6.2.zip | LICENSE-FiraCode-OFL.txt |
| Source Code Pro | 2.042R-u | SIL OFL 1.1 | https://github.com/adobe-fonts/source-code-pro/releases/download/2.042R-u/1.062R-i/1.026R-vf/TTF-source-code-pro-2.042R-u_1.062R-i.zip | LICENSE-SourceCodePro-OFL.txt |

Cascadia Mono was dropped: its release zip is 150 MB and each static face is
large, which would exceed the APK size budget.

## sha256 of the bundled files

```
5992ab9640e2df491b2f609467b1de60e8bc39b2c28db184342a0592d98f6117  FiraCode-Regular.ttf
41f6554e845e2f5b70adad3950122334b866aac436793b7742ade600067701be  FiraCode-Bold.ttf
a0bf60ef0f83c5ed4d7a75d45838548b1f6873372dfac88f71804491898d138f  JetBrainsMono-Regular.ttf
31c92d01a8a08528b718a43addf0ad3df0af2ca4b7b3290a452f70f358e14d3d  JetBrainsMono-Medium.ttf
1b3bfa1ed5665a4ce3f9feb68d2d4e40e70bf8b4b7d9a3edd418f321b4e166a0  JetBrainsMono-SemiBold.ttf
5590990c82e097397517f275f430af4546e1c45cff408bde4255dad142479dcb  JetBrainsMono-Bold.ttf
74bd80d3e42a08517cd7e1108ba3d86f2da29ac0f3065be95e0357956ab9db37  SourceCodePro-Regular.ttf
b2095e0d657e6d28dc32444a9dacabab0c9241d0bf39d96371756cc9bdbc3a5f  SourceCodePro-Bold.ttf
b35dd9d2131d5d83a9b87fe9ad22c6288fa3d17688d43302c14da29812417d63  UbuntuMono-Regular.ttf
11f15c3a6bbd998a8695fdefb3475931c3789aa035d7546f2efe78e83b352f6b  UbuntuMono-Bold.ttf
```

sha256 of the downloaded release archives:

```
6f6376c6ed2960ea8a963cd7387ec9d76e3f629125bc33d1fdcd7eb7012f7bbf  JetBrainsMono-2.304.zip
0949915ba8eb24d89fd93d10a7ff623f42830d7c5ffc3ecbf960e4ecad3e3e79  Fira_Code_v6.2.zip
0c85bac90d15c040b82939aa92bc8404420fccc02e37bbcb9c93a7f21abb52c6  TTF-source-code-pro-2.042R-u_1.062R-i.zip
```

## Inter (app UI font)

Inter 4.1 by Rasmus Andersson, SIL Open Font License 1.1 (assets/fonts/Inter-LICENSE.txt).
Source: https://github.com/rsms/inter/releases/tag/v4.1 (Inter-4.1.zip, extras/ttf:
Regular, Medium, SemiBold, Bold). Used as the open substitute for the proprietary
UI font of the app we take our layout cues from; no proprietary font is shipped.

```
9883fdd4a49d4fb66bd8177ba6625ef9a64aa45899767dde3d36aa425756b11e  Inter-4.1.zip
```
