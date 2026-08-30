#!/usr/bin/env python3
import argparse
import math
import sqlite3
import struct
from pathlib import Path


def main() -> None:
    parser = argparse.ArgumentParser(
        description="Update both Project Zomboid networkPlayers coordinate fields and the serialized player blob."
    )
    parser.add_argument("database", type=Path)
    parser.add_argument("username")
    parser.add_argument("x", type=float)
    parser.add_argument("y", type=float)
    parser.add_argument("z", type=float)
    args = parser.parse_args()

    connection = sqlite3.connect(args.database)
    try:
        connection.execute("BEGIN IMMEDIATE")
        row = connection.execute(
            "SELECT id, x, y, z, data FROM networkPlayers WHERE username = ? AND isDead = 0",
            (args.username,),
        ).fetchone()
        if row is None:
            raise SystemExit(f"No living player found for username {args.username!r}")

        player_id, column_x, column_y, column_z, raw_data = row
        data = bytearray(raw_data)
        if len(data) < 22:
            raise SystemExit(f"Serialized player data is unexpectedly short: {len(data)} bytes")

        blob_x, blob_y, blob_z = struct.unpack_from(">fff", data, 10)
        if not (
            math.isclose(blob_x, column_x, abs_tol=0.01)
            and math.isclose(blob_y, column_y, abs_tol=0.01)
            and math.isclose(blob_z, column_z, abs_tol=0.01)
        ):
            raise SystemExit(
                "Refusing update: serialized coordinates do not match the table columns "
                f"(columns={column_x, column_y, column_z}, blob={blob_x, blob_y, blob_z})"
            )

        struct.pack_into(">fff", data, 10, args.x, args.y, args.z)
        cursor = connection.execute(
            "UPDATE networkPlayers SET x = ?, y = ?, z = ?, data = ? WHERE id = ?",
            (args.x, args.y, args.z, sqlite3.Binary(data), player_id),
        )
        if cursor.rowcount != 1:
            raise SystemExit(f"Expected to update one player, updated {cursor.rowcount}")
        connection.commit()

        updated = connection.execute(
            "SELECT x, y, z, data FROM networkPlayers WHERE id = ?", (player_id,)
        ).fetchone()
        new_column_x, new_column_y, new_column_z, new_raw_data = updated
        new_blob_coordinates = struct.unpack_from(">fff", new_raw_data, 10)
        integrity = connection.execute("PRAGMA integrity_check").fetchone()[0]
        expected = (args.x, args.y, args.z)
        columns = (new_column_x, new_column_y, new_column_z)
        if columns != expected or new_blob_coordinates != expected or integrity != "ok":
            raise SystemExit(
                f"Verification failed: columns={columns}, blob={new_blob_coordinates}, integrity={integrity}"
            )

        print(f"player_id={player_id}")
        print(f"old_columns={column_x},{column_y},{column_z}")
        print(f"old_blob={blob_x},{blob_y},{blob_z}")
        print(f"new_columns={new_column_x},{new_column_y},{new_column_z}")
        print(f"new_blob={new_blob_coordinates[0]},{new_blob_coordinates[1]},{new_blob_coordinates[2]}")
        print(f"integrity_check={integrity}")
    finally:
        connection.close()


if __name__ == "__main__":
    main()
