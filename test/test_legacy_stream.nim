import os, streams, strutils, unittest

import ../src/seqfu_legacy_fastx

suite "readfx compatibility stream":
  test "reads and closes a plain FASTA stream":
    let filename = currentSourcePath().parentDir / "../data/target.fa"
    let stream = openSeqfuGzStream(filename)
    check stream.readLine() == ">ecoli comment"
    stream.close()
    expect IOError:
      discard stream.readLine()

    let fullStream = openSeqfuGzStream(filename)
    check fullStream.readAll() == readFile(filename)
    fullStream.close()

  test "reads gzip FASTQ lines and bytes":
    let filename = currentSourcePath().parentDir / "../data/illumina_1.fq.gz"
    let stream = openSeqfuGzStream(filename)
    let header = stream.readLine()
    check header.startsWith("@")
    stream.close()

    let fullStream = openSeqfuGzStream(filename)
    let content = fullStream.readAll()
    check content.startsWith(header & "\n")
    check content.contains("\n+\n")
    fullStream.close()

  test "missing plain and gzip files fail when opening":
    for extension in ["", ".gz"]:
      let filename = currentSourcePath().parentDir / ("../data/seqfu-legacy-stream-missing" & extension)
      check not fileExists(filename)
      try:
        let stream = openSeqfuGzStream(filename)
        stream.close()
        check false
      except IOError as e:
        check e.msg.contains("Cannot open file")
        check e.msg.contains(filename)
