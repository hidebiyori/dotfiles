@{
    Option = @{
        LayeredAlpha = '128'
        # Skip the extra confirmation when a deletion bypasses the Recycle Bin.
        QueryFlag = @{
            ClearBits = 0x20
        }
        # Wrap between the first and last entries in the file list.
        FilerOpt = @{
            SetBits = 0x800000
        }
    }
    Dir = @{
        ProportionalFont = '0'
    }
    KeyMap_Dir = @{
        '46' = '17' # Delete
        '74' = '22' # J
        '35' = '54' # End: Jump to bottom
    }
    KeyMap_Graph = @{
        '37' = '49' # Left: Previous image
        '39' = '48' # Right: Next image
    }
}
