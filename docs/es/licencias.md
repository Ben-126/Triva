<!-- Traducción al español de docs/licences.md: la versión francesa es la que prevalece. -->

# Licencias y atribuciones

*Última actualización: 9 de diciembre de 2026*

*Esta es una traducción. En caso de diferencia, la [versión francesa](../licences.md) prevalece.*

Triva está desarrollada con software libre, modelos de IA y datos abiertos de otros autores. Gracias a ellos. En esta página se indican sus licencias, tal y como ellos lo solicitan.

## 1. Triva

El código de Triva se publica bajo **licencia MIT** (archivo `LICENSE` del repositorio: https://github.com/Ben-126/Triva), «Copyright (c) 2026 Ben Podrojsky».

## 2. Fuentes de datos

| Fuente | Se usa para | Licencia | Nota |
|---|---|---|---|
| [Open-Meteo](https://open-meteo.com/) | El tiempo | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) | Datos meteorológicos: Open-Meteo.com (CC BY 4.0). Servicio gratuito para uso no comercial ([condiciones](https://open-meteo.com/en/terms)). |
| [Wikipedia](https://www.wikipedia.org/) | Fuentes de las respuestas | [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/) | Los textos de Wikipedia pertenecen a sus autores ([condiciones de Wikimedia](https://foundation.wikimedia.org/wiki/Policy:Terms_of_Use)). Cada fuente conserva su enlace al artículo. |
| [Marginalia Search](https://marginalia-search.com/) | Fuentes de las respuestas | [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/) | Resultados proporcionados por Marginalia Search con su clave pública, para uso no comercial ([API](https://about.marginalia-search.com/article/api/)). |
| [OpenAlex](https://openalex.org/) | Artículos científicos | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) | Datos de dominio público ([OpenAlex](https://help.openalex.org/data/how-its-built/)). |
| [arXiv](https://arxiv.org/) | Prepublicaciones científicas | Metadatos bajo [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) | Gracias a arXiv por el acceso abierto a sus metadatos. Triva no está aprobada ni respaldada por arXiv. Cada artículo conserva su propia licencia. |

Las páginas web, imágenes y vídeos que aparecen en los resultados pertenecen a sus autores. Triva muestra un enlace al original.

## 3. Pestaña «Descubrir»

Triva muestra los flujos de noticias de estos editores, respetando sus reglas de reproducción: un enlace al artículo completo, el nombre del medio, sin modificar el contenido.

| Editor | Reglas de reproducción |
|---|---|
| Numerama | [Aviso legal](https://www.numerama.com/mentions-legales/). Triva nunca envía a ninguna IA los artículos de Numerama que aparecen en «Descubrir». |
| Frandroid | [Aviso legal](https://www.frandroid.com/mentions-legales). Triva nunca envía a ninguna IA los artículos de Frandroid que aparecen en «Descubrir». <!-- à valider par Ben --> |
| The Conversation | Artículos bajo licencia [CC BY-ND 4.0](https://creativecommons.org/licenses/by-nd/4.0/) ([reglas de republicación](https://theconversation.com/fr/republishing-guidelines), [en español](https://theconversation.com/es/republishing-guidelines)): autor y sitio citados, texto no modificado. |
| elDiario.es | Artículos bajo licencia [CC BY-NC 4.0](https://creativecommons.org/licenses/by-nc/4.0/) ([aviso legal](https://www.eldiario.es/aviso-legal-eldiario-es/), apartado 3.2): solo uso no comercial (Triva es gratuita y sin publicidad), autor y medio citados; solo se usa un extracto breve del flujo (acortado a 300 caracteres), sin imágenes. |
| ESPN, ESPN Deportes | [Condiciones de los canales RSS](https://www.espn.com/espn/news/story?page=rssinfo). Triva nunca envía a ninguna IA los artículos de ESPN que aparecen en «Descubrir». <!-- à valider par Ben --> |
| Variety, Deadline, The Hollywood Reporter, ARTnews, Billboard Español (Penske Media) | [Condiciones de uso](https://pmc.com/terms-of-use), apartado 19 «Content Feeds»; sin imágenes (apartado 14). Triva nunca envía a ninguna IA los artículos de estos medios que aparecen en «Descubrir». <!-- à valider par Ben --> |

## 4. Modelos de IA locales (MLX)

Los modelos **Qwen3 0.6B, Qwen3 1.7B, Qwen3 4B, Qwen3 8B, Qwen3 14B, Qwen3 30B-A3B, Qwen3 32B** los ha creado el equipo Qwen de **Alibaba Cloud** y se publican bajo **licencia Apache 2.0** («Copyright 2024 Alibaba Cloud»). Triva ofrece sus conversiones MLX de 4 bits publicadas por [mlx-community](https://huggingface.co/mlx-community) en Hugging Face. No están incluidas en la app: te las descargas si quieres. Modelos originales: [Qwen en Hugging Face](https://huggingface.co/Qwen). Texto de la licencia Apache 2.0: sección 6.

Apple Intelligence es un servicio de Apple, sujeto a las condiciones de Apple.

## 5. Software libre incluido en Triva

| Componente | Versión | Licencia | Copyright |
|---|---|---|---|
| [ClaudeForFoundationModels](https://github.com/anthropics/ClaudeForFoundationModels) | revisión fd965bf (rama, sin versión) | Apache-2.0 | Copyright 2026 Anthropic PBC |
| [EventSource](https://github.com/mattt/EventSource) | 1.5.1 | MIT | Copyright 2025 Mattt (https://mat.tt) |
| [MLX Swift](https://github.com/ml-explore/mlx-swift) | 0.31.6 | MIT | Copyright (c) 2023 ml-explore |
| [MLX (integrado en Cmlx)](https://github.com/ml-explore/mlx) | versión integrada por mlx-swift 0.31.6 | MIT | Copyright © 2023 Apple Inc. |
| [MLX C (integrado en Cmlx)](https://github.com/ml-explore/mlx-c) | versión integrada por mlx-swift 0.31.6 | MIT | Copyright (c) 2023 ml-explore |
| [metal-cpp (integrado en Cmlx)](https://developer.apple.com/metal/cpp/) | metal-cpp_macOS15_iOS18-beta, con corrección de mlx-swift | Apache-2.0 | Copyright © 2024 Apple Inc. |
| [{fmt}](https://github.com/fmtlib/fmt) | 12.1.0 | MIT | Copyright (c) 2012 - present, Victor Zverovich and {fmt} contributors |
| [JSON for Modern C++ (nlohmann/json)](https://github.com/nlohmann/json) | 3.11.3 | MIT | Copyright (c) 2013-2022 Niels Lohmann |
| [MLX Swift LM](https://github.com/ml-explore/mlx-swift-lm) | revisión 37688d2 (rama, sin versión) | MIT | Copyright (c) 2024 ml-explore |
| [XGrammar (integrado en mlx-swift-lm)](https://github.com/mlc-ai/xgrammar) | v0.1.30 | Apache-2.0 | Copyright (c) 2024 by XGrammar Contributors |
| [PicoJSON (integrado en XGrammar)](https://github.com/kazuho/picojson) | versión integrada por XGrammar v0.1.30 | BSD-2-Clause | Copyright 2009-2010 Cybozu Labs, Inc. ; Copyright 2011-2014 Kazuho Oku |
| [DLPack (integrado en XGrammar)](https://github.com/dmlc/dlpack) | versión integrada por XGrammar v0.1.30 | Apache-2.0 | Copyright (c) 2017 by Contributors |
| [Swift Hugging Face](https://github.com/huggingface/swift-huggingface) | 0.9.0 | Apache-2.0 | Copyright 2025 Hugging Face SAS. |
| [Swift Transformers](https://github.com/huggingface/swift-transformers) | 1.3.3 | Apache-2.0 | Copyright 2022 Hugging Face SAS. |
| [Swift Jinja](https://github.com/huggingface/swift-jinja) | 2.4.2 | Apache-2.0 | Copyright 2022 Hugging Face SAS. |
| [Swift Crypto](https://github.com/apple/swift-crypto) | 4.5.1 | Apache-2.0 | Copyright (c) 2019-2025 Apple Inc. and the SwiftCrypto project authors |
| [Swift ASN.1](https://github.com/apple/swift-asn1) | 1.7.1 | Apache-2.0 | Copyright 2022 The SwiftASN1 Project |
| [Swift Collections](https://github.com/apple/swift-collections) | 1.6.0 | Apache-2.0 + Runtime Library Exception | Copyright (c) 2021 - 2026 Apple Inc. and the Swift project authors |
| [Swift Numerics](https://github.com/apple/swift-numerics) | 1.1.1 | Apache-2.0 + Runtime Library Exception | Copyright (c) 2020-2025 Apple Inc. and the Swift Numerics project authors |
| [yyjson](https://github.com/ibireme/yyjson) | 0.12.0 | MIT | Copyright (c) 2020 YaoYuan <ibireme@gmail.com> |

Notas:
- XGrammar, PicoJSON y DLPack están incluidos en MLX Swift LM; MLX, MLX C, metal-cpp, {fmt} y JSON for Modern C++ están incluidos en MLX Swift.
- Swift Collections y Swift Numerics (Runtime Library Exception) y {fmt} (excepción opcional) no necesitan esta aclaración: se incluye por cortesía.
- No se ha encontrado Swift ASN.1 en la app compilada; se mantiene en la lista por precaución. <!-- à reconfirmer (M5) -->
- Herramientas que solo se usaron para crear la app, no incluidas: Swift Argument Parser, Swift Syntax.

## 6. Textos de las licencias

### Licencia MIT

Para cada componente con licencia MIT de la tabla, con la línea de copyright indicada:

```
Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

Excepción opcional de {fmt}:

```
--- Optional exception to the license ---

As an exception, if, as a result of your compiling your source code, portions
of this Software are embedded into a machine-executable object form of such
source code, you may redistribute such embedded portions in such object form
without including the above copyright and permission notices.
```

### Licencia BSD de 2 cláusulas (PicoJSON)

```
Copyright 2009-2010 Cybozu Labs, Inc.
Copyright 2011-2014 Kazuho Oku
All rights reserved.

Redistribution and use in source and binary forms, with or without
modification, are permitted provided that the following conditions are met:

1. Redistributions of source code must retain the above copyright notice,
   this list of conditions and the following disclaimer.

2. Redistributions in binary form must reproduce the above copyright notice,
   this list of conditions and the following disclaimer in the documentation
   and/or other materials provided with the distribution.

THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS"
AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE
IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE
ARE DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT HOLDER OR CONTRIBUTORS BE
LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR
CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF
SUBSTITUTE GOODS OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS
INTERRUPTION) HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN
CONTRACT, STRICT LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE)
ARISING IN ANY WAY OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE
POSSIBILITY OF SUCH DAMAGE.
```

### Licencia Apache 2.0

Se aplica a los componentes con licencia Apache-2.0 y a los modelos Qwen3, con su línea de copyright.

```
Apache License
                           Version 2.0, January 2004
                        http://www.apache.org/licenses/

   TERMS AND CONDITIONS FOR USE, REPRODUCTION, AND DISTRIBUTION

   1. Definitions.

      "License" shall mean the terms and conditions for use, reproduction,
      and distribution as defined by Sections 1 through 9 of this document.

      "Licensor" shall mean the copyright owner or entity authorized by
      the copyright owner that is granting the License.

      "Legal Entity" shall mean the union of the acting entity and all
      other entities that control, are controlled by, or are under common
      control with that entity. For the purposes of this definition,
      "control" means (i) the power, direct or indirect, to cause the
      direction or management of such entity, whether by contract or
      otherwise, or (ii) ownership of fifty percent (50%) or more of the
      outstanding shares, or (iii) beneficial ownership of such entity.

      "You" (or "Your") shall mean an individual or Legal Entity
      exercising permissions granted by this License.

      "Source" form shall mean the preferred form for making modifications,
      including but not limited to software source code, documentation
      source, and configuration files.

      "Object" form shall mean any form resulting from mechanical
      transformation or translation of a Source form, including but
      not limited to compiled object code, generated documentation,
      and conversions to other media types.

      "Work" shall mean the work of authorship, whether in Source or
      Object form, made available under the License, as indicated by a
      copyright notice that is included in or attached to the work
      (an example is provided in the Appendix below).

      "Derivative Works" shall mean any work, whether in Source or Object
      form, that is based on (or derived from) the Work and for which the
      editorial revisions, annotations, elaborations, or other modifications
      represent, as a whole, an original work of authorship. For the purposes
      of this License, Derivative Works shall not include works that remain
      separable from, or merely link (or bind by name) to the interfaces of,
      the Work and Derivative Works thereof.

      "Contribution" shall mean any work of authorship, including
      the original version of the Work and any modifications or additions
      to that Work or Derivative Works thereof, that is intentionally
      submitted to Licensor for inclusion in the Work by the copyright owner
      or by an individual or Legal Entity authorized to submit on behalf of
      the copyright owner. For the purposes of this definition, "submitted"
      means any form of electronic, verbal, or written communication sent
      to the Licensor or its representatives, including but not limited to
      communication on electronic mailing lists, source code control systems,
      and issue tracking systems that are managed by, or on behalf of, the
      Licensor for the purpose of discussing and improving the Work, but
      excluding communication that is conspicuously marked or otherwise
      designated in writing by the copyright owner as "Not a Contribution."

      "Contributor" shall mean Licensor and any individual or Legal Entity
      on behalf of whom a Contribution has been received by Licensor and
      subsequently incorporated within the Work.

   2. Grant of Copyright License. Subject to the terms and conditions of
      this License, each Contributor hereby grants to You a perpetual,
      worldwide, non-exclusive, no-charge, royalty-free, irrevocable
      copyright license to reproduce, prepare Derivative Works of,
      publicly display, publicly perform, sublicense, and distribute the
      Work and such Derivative Works in Source or Object form.

   3. Grant of Patent License. Subject to the terms and conditions of
      this License, each Contributor hereby grants to You a perpetual,
      worldwide, non-exclusive, no-charge, royalty-free, irrevocable
      (except as stated in this section) patent license to make, have made,
      use, offer to sell, sell, import, and otherwise transfer the Work,
      where such license applies only to those patent claims licensable
      by such Contributor that are necessarily infringed by their
      Contribution(s) alone or by combination of their Contribution(s)
      with the Work to which such Contribution(s) was submitted. If You
      institute patent litigation against any entity (including a
      cross-claim or counterclaim in a lawsuit) alleging that the Work
      or a Contribution incorporated within the Work constitutes direct
      or contributory patent infringement, then any patent licenses
      granted to You under this License for that Work shall terminate
      as of the date such litigation is filed.

   4. Redistribution. You may reproduce and distribute copies of the
      Work or Derivative Works thereof in any medium, with or without
      modifications, and in Source or Object form, provided that You
      meet the following conditions:

      (a) You must give any other recipients of the Work or
          Derivative Works a copy of this License; and

      (b) You must cause any modified files to carry prominent notices
          stating that You changed the files; and

      (c) You must retain, in the Source form of any Derivative Works
          that You distribute, all copyright, patent, trademark, and
          attribution notices from the Source form of the Work,
          excluding those notices that do not pertain to any part of
          the Derivative Works; and

      (d) If the Work includes a "NOTICE" text file as part of its
          distribution, then any Derivative Works that You distribute must
          include a readable copy of the attribution notices contained
          within such NOTICE file, excluding those notices that do not
          pertain to any part of the Derivative Works, in at least one
          of the following places: within a NOTICE text file distributed
          as part of the Derivative Works; within the Source form or
          documentation, if provided along with the Derivative Works; or,
          within a display generated by the Derivative Works, if and
          wherever such third-party notices normally appear. The contents
          of the NOTICE file are for informational purposes only and
          do not modify the License. You may add Your own attribution
          notices within Derivative Works that You distribute, alongside
          or as an addendum to the NOTICE text from the Work, provided
          that such additional attribution notices cannot be construed
          as modifying the License.

      You may add Your own copyright statement to Your modifications and
      may provide additional or different license terms and conditions
      for use, reproduction, or distribution of Your modifications, or
      for any such Derivative Works as a whole, provided Your use,
      reproduction, and distribution of the Work otherwise complies with
      the conditions stated in this License.

   5. Submission of Contributions. Unless You explicitly state otherwise,
      any Contribution intentionally submitted for inclusion in the Work
      by You to the Licensor shall be under the terms and conditions of
      this License, without any additional terms or conditions.
      Notwithstanding the above, nothing herein shall supersede or modify
      the terms of any separate license agreement you may have executed
      with Licensor regarding such Contributions.

   6. Trademarks. This License does not grant permission to use the trade
      names, trademarks, service marks, or product names of the Licensor,
      except as required for reasonable and customary use in describing the
      origin of the Work and reproducing the content of the NOTICE file.

   7. Disclaimer of Warranty. Unless required by applicable law or
      agreed to in writing, Licensor provides the Work (and each
      Contributor provides its Contributions) on an "AS IS" BASIS,
      WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or
      implied, including, without limitation, any warranties or conditions
      of TITLE, NON-INFRINGEMENT, MERCHANTABILITY, or FITNESS FOR A
      PARTICULAR PURPOSE. You are solely responsible for determining the
      appropriateness of using or redistributing the Work and assume any
      risks associated with Your exercise of permissions under this License.

   8. Limitation of Liability. In no event and under no legal theory,
      whether in tort (including negligence), contract, or otherwise,
      unless required by applicable law (such as deliberate and grossly
      negligent acts) or agreed to in writing, shall any Contributor be
      liable to You for damages, including any direct, indirect, special,
      incidental, or consequential damages of any character arising as a
      result of this License or out of the use or inability to use the
      Work (including but not limited to damages for loss of goodwill,
      work stoppage, computer failure or malfunction, or any and all
      other commercial damages or losses), even if such Contributor
      has been advised of the possibility of such damages.

   9. Accepting Warranty or Additional Liability. While redistributing
      the Work or Derivative Works thereof, You may choose to offer,
      and charge a fee for, acceptance of support, warranty, indemnity,
      or other liability obligations and/or rights consistent with this
      License. However, in accepting such obligations, You may act only
      on Your own behalf and on Your sole responsibility, not on behalf
      of any other Contributor, and only if You agree to indemnify,
      defend, and hold each Contributor harmless for any liability
      incurred by, or claims asserted against, such Contributor by reason
      of your accepting any such warranty or additional liability.

   END OF TERMS AND CONDITIONS

   APPENDIX: How to apply the Apache License to your work.

      To apply the Apache License to your work, attach the following
      boilerplate notice, with the fields enclosed by brackets "[]"
      replaced with your own identifying information. (Don't include
      the brackets!)  The text should be enclosed in the appropriate
      comment syntax for the file format. We also recommend that a
      file or class name and description of purpose be included on the
      same "printed page" as the copyright notice for easier
      identification within third-party archives.

   Copyright [yyyy] [name of copyright owner]

   Licensed under the Apache License, Version 2.0 (the "License");
   you may not use this file except in compliance with the License.
   You may obtain a copy of the License at

       http://www.apache.org/licenses/LICENSE-2.0

   Unless required by applicable law or agreed to in writing, software
   distributed under the License is distributed on an "AS IS" BASIS,
   WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
   See the License for the specific language governing permissions and
   limitations under the License.
```

Runtime Library Exception (Swift Collections, Swift Numerics):

```
## Runtime Library Exception to the Apache 2.0 License: ##


    As an exception, if you use this Software to compile your source code and
    portions of this Software are embedded into the binary product as a result,
    you may redistribute such product without providing attribution as would
    otherwise be required by Sections 4(a), 4(b) and 4(d) of the License.
```

### Archivos NOTICE

### XGrammar (integrado en mlx-swift-lm) — NOTICE

```
XGrammar

Copyright (c) 2024 by XGrammar Contributors
```

### Swift Crypto — NOTICE

```
                            The SwiftCrypto Project
                            =======================

Please visit the SwiftCrypto web site for more information:

  * https://github.com/apple/swift-crypto

Copyright 2019 The SwiftCrypto Project

The SwiftCrypto Project licenses this file to you under the Apache License,
version 2.0 (the "License"); you may not use this file except in compliance
with the License. You may obtain a copy of the License at:

  https://www.apache.org/licenses/LICENSE-2.0

Unless required by applicable law or agreed to in writing, software
distributed under the License is distributed on an "AS IS" BASIS, WITHOUT
WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied. See the
License for the specific language governing permissions and limitations
under the License.

Also, please refer to each LICENSE.<component>.txt file, which is located in
the 'license' directory of the distribution file, for the license terms of the
components that this product depends on.

-------------------------------------------------------------------------------

This product contains test vectors from Google's wycheproof project.

  * LICENSE (Apache License 2.0):
    * https://github.com/C2SP/wycheproof/blob/31387e2cd596587c859c611027b6a44d2e2b65ff/LICENSE
  * HOMEPAGE:
    * https://github.com/google/wycheproof

---

This product contains a derivation of various files from SwiftNIO.

  * LICENSE (Apache License 2.0):
    * https://www.apache.org/licenses/LICENSE-2.0
  * HOMEPAGE:
    * https://github.com/apple/swift-nio
```

### Swift ASN.1 — NOTICE

```
                            The SwiftASN1 Project
                            =====================

Please visit the SwiftASN1 web site for more information:

  * https://github.com/apple/swift-asn1

Copyright 2022 The SwiftASN1 Project

The SwiftASN1 Project licenses this file to you under the Apache License,
version 2.0 (the "License"); you may not use this file except in compliance
with the License. You may obtain a copy of the License at:

  https://www.apache.org/licenses/LICENSE-2.0

Unless required by applicable law or agreed to in writing, software
distributed under the License is distributed on an "AS IS" BASIS, WITHOUT
WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied. See the
License for the specific language governing permissions and limitations
under the License.

Also, please refer to each LICENSE.txt file, which is located in
the 'license' directory of the distribution file, for the license terms of the
components that this product depends on.

---

This product contains derivations of various scripts from SwiftNIO.

  * LICENSE (Apache License 2.0):
    * https://www.apache.org/licenses/LICENSE-2.0
  * HOMEPAGE:
    * https://github.com/apple/swift-nio
    
---

This product contains derivations of various scripts from Swift OpenAPI Generator.

  * LICENSE (Apache License 2.0):
    * https://www.apache.org/licenses/LICENSE-2.0
  * HOMEPAGE:
    * https://github.com/apple/swift-openapi-generator
```
