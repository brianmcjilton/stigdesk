# Third-party notices

STIG Desk is independent of DISA and the upstream projects below. These resources retain their respective terms. No font files or third-party application binaries are distributed.

- [DISA Cyber Exchange](https://www.cyber.mil/stigs/srg-stig-tools/) supplies the CKLB 1.0 schema in `macstig/schema.json` and the Viewer 3.8.1 catalog data in AssetTypeStore.xml, LabelStore.xml and StigCatalog.xml. See [provenance and checksums](Acceptance.md#provenance-and-repeatability).
- The public XML, CKL and CKLB fixtures in Tests/Data come from [STIG Manager client modules](https://github.com/NUWCDIVNPT/stig-manager-client-modules/tree/58cae3223215b734dd891e9d24a1da2ad44f60b3/test-files/parsers). Library.zip packages the two truncated benchmarks. The training checklist and rule screenshots use those benchmarks with synthetic findings.
- macOS provides libarchive at runtime. The CArchive folder declares the subset of its interface used for reading ZIPs.

The following notice is reproduced from the [fixture repository](https://github.com/NUWCDIVNPT/stig-manager-client-modules/blob/58cae3223215b734dd891e9d24a1da2ad44f60b3/LICENSE.md).

## MIT License

```
Copyright (c) 2020-2026 U.S. Federal Government (in countries where recognized)
Copyright (c) 2020-2026 Science Applications International Corporation
Copyright (c) 2020-2026 Rite-Solutions, An Arcfield Company

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.
```
