"""Prepare ephemeral signing inputs for GitHub Actions without printing secrets."""
import base64
import os
from pathlib import Path


def as_properties_string(value):
    # Java .properties parser decodes UTF-16 escapes, including surrogate pairs.
    raw = value.encode('utf-16-be')
    return ''.join('\\u' + raw[i:i+2].hex() for i in range(0, len(raw), 2))


def main():
    names = ['KEYSTORE_BASE64', 'KEY_ALIAS', 'KEY_PASSWORD', 'STORE_PASSWORD']
    blob, alias, password, store = (os.environ.get(n, '') for n in names)
    if not all((blob, alias, password, store)):
        print('::warning::Incomplete signing secrets. Debug-signed release for testing only.')
        return
    os.umask(0o077)
    keystore = Path(os.environ['RUNNER_TEMP']) / 'rhris-signing.jks'
    keystore.write_bytes(base64.b64decode(''.join(blob.split()), validate=True))
    items = dict(storeFile=str(keystore), keyAlias=alias,
                 keyPassword=password, storePassword=store)
    Path('android/key.properties').write_text(
        ''.join(f'{k}={as_properties_string(v)}\n' for k, v in items.items()),
        encoding='ascii')
    print('Signing configuration ready.')


if __name__ == '__main__':
    main()

