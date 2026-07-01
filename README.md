# sophie [^1]

A command-line wrapper for managing dynamic DNS [^2] records via `nsupdate`.

<details open>
<summary>sophie.gif</summary>
<img src="./sophie.gif" width="640">
</details>

## Requirements

- `bash`
- `dialog`
- `nsupdate` (bind-utils / dnsutils)
- tsig key file(s) for each managed zone

## Configuration

Edit `sophie.conf`:

```bash
DEFAULT_TTL=300
ZONE_NAME="example.com"
ZONE_SERVER["${ZONE_NAME}"]="IP.AD.DR.ESS"
ZONE_KEY["${ZONE_NAME}"]="/path/to/example.com.key"
```

## Usage

```bash
./sophie.sh
```


[^1]: [Sophie Germain](https://en.wikipedia.org/wiki/Sophie_Germain)
[^2]: [53_(number)](https://en.wikipedia.org/wiki/53_(number)) 


