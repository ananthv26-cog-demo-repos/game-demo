import errno
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

from tools.crissy_showcase import publish


class PublishTests(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.encoded = Path(directory.name) / "encoded.mp4"
        self.encoded.write_bytes(b"verified MP4")
        self.output = Path(directory.name) / "showcase.mp4"
        link = patch("tools.crissy_showcase.os.link", side_effect=OSError(errno.EOPNOTSUPP, "no links"))
        link.start()
        self.addCleanup(link.stop)

    def test_copies_when_hard_links_are_unavailable(self):
        publish(self.encoded, self.output)
        self.assertEqual(self.output.read_bytes(), self.encoded.read_bytes())

    def test_leaves_existing_output_untouched(self):
        self.output.write_bytes(b"existing MP4")
        with self.assertRaises(FileExistsError):
            publish(self.encoded, self.output)
        self.assertEqual(self.output.read_bytes(), b"existing MP4")

    def test_removes_partial_output_when_copy_fails(self):
        def fail(source, target):
            target.write(source.read(1))
            raise OSError(errno.ENOSPC, "disk full")

        with patch("tools.crissy_showcase.shutil.copyfileobj", side_effect=fail):
            with self.assertRaises(OSError) as error:
                publish(self.encoded, self.output)
        self.assertEqual(error.exception.errno, errno.ENOSPC)
        self.assertFalse(self.output.exists())
        self.assertEqual(self.encoded.read_bytes(), b"verified MP4")
