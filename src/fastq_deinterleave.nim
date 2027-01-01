import os
import docopt
import readfx, iterutils
import ./seqfu_utils

proc deinterleavePairName(name: string, mate: char): string =
  ## Compare common read names while accepting matching /1 and /2 suffixes.
  if name.len >= 2 and name[^2] == '/' and name[^1] in {'1', '2'}:
    if name.len == 2 or name[^1] != mate:
      return ""
    return name[0 ..< name.len - 2]
  return name


proc fastq_deinterleave(argv: var seq[string]): int =
  let args = docopt("""
dei: deinterleave FASTQ files

  Usage: dei [options] -o basename <interleaved-fastq>

  -o --output-basename "str"     save output to output_R1.fq and output_R2.fq
  -f --for-ext "R1"              extension for R1 file [default: _R1.fq]
  -r --rev-ext "R2"              extension for R2 file [default: _R2.fq]
  -c --check                     enable careful mode (check sequence names and numbers)
  -v --verbose                   print verbose output

  -s --strip-comments            skip comments
  -p --prefix "string"           rename sequences (append a progressive number)

notes:
    use "-" as input filename to read from STDIN

example:

    dei -o newfile file.fq

  """, version=version(), argv=argv)


  var
    input_file = $args["<interleaved-fastq>"]
    output_base = $args["--output-basename"]
    tag_R1   = $args["--for-ext"]
    tag_R2   = $args["--rev-ext"]
    prefix   = $args["--prefix"]
    output_1 = output_base & tag_R1
    output_2 = output_base & tag_R2

  let checkNames = bool(args["--check"])
  stripComments = args["--strip-comments"]
  verbose = args["--verbose"]

  if input_file != "-" and not fileExists(input_file):
    stderr.writeLine("FATAL ERROR: File ", input_file, " not found.")
    return 1
  elif input_file == "-":
    if getEnv("SEQFU_QUIET") == "":
      stderr.writeLine("[seqfu deinterleave] Waiting for STDIN... [Ctrl-C to quit, type with --help for info].")

  if normalizedPath(absolutePath(output_1)) == normalizedPath(absolutePath(output_2)) or
      (fileExists(output_1) and fileExists(output_2) and sameFile(output_1, output_2)):
    stderr.writeLine("ERROR: R1 and R2 output paths refer to the same file.")
    return 1
  if input_file != "-":
    for outputPath in [output_1, output_2]:
      if normalizedPath(absolutePath(input_file)) == normalizedPath(absolutePath(outputPath)) or
          (fileExists(outputPath) and sameFile(input_file, outputPath)):
        stderr.writeLine("ERROR: Output would overwrite input file: ", outputPath)
        return 1

  var outStream1, outStream2: File
  if not open(outStream1, output_1, fmWrite):
    stderr.writeLine("ERROR: Unable to open R1 output: ", output_1)
    return 1
  defer: outStream1.close()
  if not open(outStream2, output_2, fmWrite):
    stderr.writeLine("ERROR: Unable to open R2 output: ", output_2)
    return 1
  defer: outStream2.close()

  if verbose:
    stderr.writeLine("- file:\t", input_file)
    stderr.writeLine("- output1:\t", output_1)
    stderr.writeLine("- output2:\t", output_2)
    stderr.writeLine("- stripcomm:\t", stripComments)

  var 
    c = 0
    record1: FQRecord
    n1, n2: string

  for record2 in readFQ(input_file):
    n2 = record2.name
    c += 1
    if (c mod 2 == 0):
      if checkNames:
        let pair1 = deinterleavePairName(record1.name, '1')
        let pair2 = deinterleavePairName(record2.name, '2')
        if pair1.len == 0 or pair1 != pair2:
          stderr.writeLine("ERROR: Sequence name mismatch at pair ", c div 2,
                           ": ", record1.name, " != ", record2.name)
          return 1
      print_seq(record1, outStream1, rename=n1)
      print_seq(record2, outStream2, rename=n2)
    if prefix != "nil":
        n1 = prefix & $c
        n2 = prefix & $c
    
    
    record1 = record2
    n1= n2

  if (c mod 2) != 0:
    stderr.writeLine("ERROR: Unpaired final read after ", c, " records: ", record1.name)
    return 1

  return 0
