<p align="center">
    <picture>
        <source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/braycarlson/lacuna/main/assets/lacuna-lockup-mono-outline-on-dark.svg">
        <source media="(prefers-color-scheme: light)" srcset="https://raw.githubusercontent.com/braycarlson/lacuna/main/assets/lacuna-lockup-mono-outline-on-light.svg">
        <img alt="lacuna" src="https://raw.githubusercontent.com/braycarlson/lacuna/main/assets/lacuna-lockup-mono-outline-on-light.svg" width="460">
    </picture>
</p>

<p align="center">
    <em>A library for writing Python extension modules in Zig.</em>
</p>

<p align="center">
    <a href="https://braycarlson.github.io/lacuna/"><img alt="python" src="https://img.shields.io/badge/python-3.11%2B-blue.svg?style=flat-square"></a>
    <a href="https://github.com/braycarlson/lacuna/blob/main/build.zig.zon"><img alt="zig" src="https://img.shields.io/badge/zig-0.17.1%2B-blue.svg?style=flat-square"></a>
    <a href="https://github.com/braycarlson/lacuna/blob/main/LICENSE"><img alt="license" src="https://img.shields.io/badge/license-MIT-blue.svg?style=flat-square"></a>
</p>

<p align="center">
    <a href="https://braycarlson.github.io/lacuna/"><strong>Website</strong></a>
    &middot;
    <a href="https://github.com/braycarlson/lacuna/tree/main/examples"><strong>Examples</strong></a>
</p>

<br>

lacuna generates the conversions to and from Python at compile time for the functions, classes and enums in a Zig module. The library uses Python's limited API, and one abi3 wheel per platform supports Python 3.11 and later. The `lacuna` command creates, builds and publishes a project. The library is similar to PyO3 and maturin for Rust.
