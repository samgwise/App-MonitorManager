unit module App::MonitorManager::Monitor;

class Display is export {
    has Str $.name;
    has Bool $.connected;
    has Bool $.active is rw;
    has Str $.resolution is rw;
    has Str $.position is rw;
    has Str $.rotation is rw;
    has Str @.available-modes is rw;
    has Str $.preferred-mode is rw;
    has Bool $.primary is rw;

    method Str(--> Str) {
        my $status = $!connected ?? 'connected' !! 'disconnected';
        $status ~= ' (active)' if $!active;
        $status ~= ' (primary)' if $!primary;
        return "$!name: $status - $!resolution @ $!position";
    }
}

sub parse-xrandr-output(Str $xrandr-output --> Array[Display]) is export {
    my Display @displays;
    
    for $xrandr-output.lines -> $line {
        if $line ~~ /^(\S+) \s+ (connected|disconnected) (.*)$/ {
            my $name = $0.Str;
            my $connected = $1.Str eq 'connected';
            my $rest = $2.Str;
            
            my $display = Display.new(
                name => $name,
                connected => $connected,
                active => False,
                primary => False,
                resolution => '',
                position => '',
                rotation => 'normal',
                available-modes => [],
            );
            
            # Parse connection details if connected
            if $connected {
                if $rest ~~ /primary/ {
                    $display.primary = True;
                }
                
                if $rest ~~ /(\d+x\d+)\+(\d+)\+(\d+)/ {
                    $display.active = True;
                    $display.resolution = $0.Str;
                    $display.position = "{$1}x{$2}";
                }
                
                if $rest ~~ /(left|right|inverted|normal)/ {
                    $display.rotation = $0.Str;
                }
            }
            
            @displays.push: $display;
        }
        # Parse available modes for the last display
        elsif $line ~~ /^\s+(\d+x\d+)/ && @displays {
            my $mode = $0.Str;
            my $last-display = @displays[*-1];
            $last-display.available-modes.push: $mode;
            
            # Check if this is the preferred mode (marked with +)
            if $line ~~ /\+/ {
                $last-display.preferred-mode = $mode;
            }
        }
    }
    
    return @displays;
}

sub get-displays(--> Array[Display]) is export {
    my $xrandr-output = run('xrandr', '--query', :out).out.slurp-rest;
    return parse-xrandr-output($xrandr-output);
}

sub get-connected-displays(--> List) is export {
    return get-displays().grep(*.connected).List;
}

sub get-active-displays(--> Array[Display]) is export {
    return get-displays().grep(*.active).Array;
}

sub get-primary-display(--> Display) is export {
    my $displays = get-displays();
    return $displays.first(*.primary) // $displays.first(*.active);
}

# Testable versions that work with provided display arrays
sub filter-connected-displays(@displays) is export {
    return @displays.grep(*.connected).Array;
}

sub filter-active-displays(@displays) is export {
    return @displays.grep(*.active).Array;
}

sub find-primary-display(@displays --> Display) is export {
    return @displays.first(*.primary) // @displays.first(*.active);
}

sub find-laptop-display(@displays --> Display) is export {
    return @displays.first(*.name.contains('eDP')) // @displays.first(*.connected);
}

# Information processing functions
sub calculate-total-resolution(@displays --> Str) is export {
    my $total-width = 0;
    my $max-height = 0;
    
    for @displays.grep(*.active) -> $display {
        if $display.resolution ~~ /(\d+)x(\d+)/ {
            $total-width += $0.Int;
            $max-height = max($max-height, $1.Int);
        }
    }
    
    return $total-width > 0 ?? "{$total-width}x{$max-height}" !! '0x0';
}

sub find-minimum-resolution(@displays --> Str) is export {
    my $min-pixels = Inf;
    my $min-resolution = '';
    
    for @displays.grep(*.connected) -> $display {
        next unless $display.preferred-mode;
        if $display.preferred-mode ~~ /(\d+)x(\d+)/ {
            my $pixels = $0.Int * $1.Int;
            if $pixels < $min-pixels {
                $min-pixels = $pixels;
                $min-resolution = $display.preferred-mode;
            }
        }
    }
    
    return $min-resolution;
}

sub find-maximum-resolution(@displays --> Str) is export {
    my $max-pixels = 0;
    my $max-resolution = '';
    
    for @displays.grep(*.connected) -> $display {
        next unless $display.preferred-mode;
        if $display.preferred-mode ~~ /(\d+)x(\d+)/ {
            my $pixels = $0.Int * $1.Int;
            if $pixels > $max-pixels {
                $max-pixels = $pixels;
                $max-resolution = $display.preferred-mode;
            }
        }
    }
    
    return $max-resolution;
}

sub find-common-resolutions(@displays --> Array[Str]) is export {
    my @connected = @displays.grep(*.connected);
    return Array[Str].new if @connected.elems < 2;
    
    # Start with the first display's available modes as the initial set
    my Str @common = @connected[0].available-modes;
    
    # Intersect with each subsequent display's available modes
    for @connected[1..*] -> $display {
        @common = @common.grep(-> $mode { $mode (elem) $display.available-modes });
    }
    
    return @common;
}

sub find-largest-common-resolution(@displays --> Str) is export {
    my @common = find-common-resolutions(@displays);
    return '' if @common.elems == 0;
    
    my $max-pixels = 0;
    my $best-resolution = '';
    
    for @common -> $resolution {
        if $resolution ~~ /(\d+)x(\d+)/ {
            my $pixels = $0.Int * $1.Int;
            if $pixels > $max-pixels {
                $max-pixels = $pixels;
                $best-resolution = $resolution;
            }
        }
    }
    
    return $best-resolution;
}

sub validate-multi-monitor-config(@displays --> Bool) is export {
    my @connected = @displays.grep(*.connected);
    return @connected.elems >= 2;
}

sub validate-mirror-config(@displays --> Bool) is export {
    my @connected = @displays.grep(*.connected);
    return False if @connected.elems < 2;
    
    for @connected -> $display {
        return False unless $display.preferred-mode && $display.preferred-mode ne '';
    }
    
    return True;
}

sub get-display-summary(@displays --> Hash) is export {
    return {
        total => +@displays,
        connected => +@displays.grep(*.connected),
        active => +@displays.grep(*.active),
        primary-count => +@displays.grep(*.primary),
        total-resolution => calculate-total-resolution(@displays),
        min-resolution => find-minimum-resolution(@displays),
        max-resolution => find-maximum-resolution(@displays)
    };
}

sub analyze-display-layout(@displays --> Hash) is export {
    my @active = @displays.grep(*.active);
    my $layout-type = '';
    my @positions = [];
    
    if @active.elems == 0 {
        $layout-type = 'none';
    } elsif @active.elems == 1 {
        $layout-type = 'single';
    } else {
        # Check if displays are mirrored (same position)
        my $first-pos = @active[0].position;
        my $all-same = True;
        for @active -> $display {
            if $display.position ne $first-pos {
                $all-same = False;
                last;
            }
        }
        if $all-same {
            $layout-type = 'mirrored';
        } else {
            $layout-type = 'extended';
        }
    }
    
    for @active -> $display {
        @positions.push: { name => $display.name, position => $display.position, resolution => $display.resolution };
    }
    
    return {
        type => $layout-type,
        display-count => +@active,
        positions => @positions
    };
}

sub set-multi-monitor-config() is export {
    my @connected = get-connected-displays();
    return False unless @connected > 1;
    
    my @cmd = 'xrandr';
    my $x-offset = 0;
    
    for @connected -> $display {
        @cmd.push: '--output', $display.name;
        
        if $display.preferred-mode {
            @cmd.push: '--mode', $display.preferred-mode;
        } else {
            @cmd.push: '--auto';
        }
        
        @cmd.push: '--pos', "{$x-offset}x0";
        
        # Set first display as primary
        if $x-offset == 0 {
            @cmd.push: '--primary';
        }
        
        # Calculate offset for next display
        if $display.preferred-mode && $display.preferred-mode ~~ /(\d+)x(\d+)/ {
            $x-offset += $0.Int;
        } else {
            $x-offset += 1920; # fallback width
        }
    }
    
    my $result = run(|@cmd, :out, :err);
    return $result.exitcode == 0;
}

sub set-mirror-config() is export {
    my @connected = get-connected-displays();
    return False unless @connected > 1;
    
    # Find the largest common resolution among all connected displays
    my $mirror-resolution = find-largest-common-resolution(@connected);
    
    # Fall back to minimum preferred resolution if no common resolution found
    if !$mirror-resolution {
        my $min-pixels = Inf;
        for @connected -> $display {
            next unless $display.preferred-mode;
            if $display.preferred-mode ~~ /(\d+)x(\d+)/ {
                my $pixels = $0.Int * $1.Int;
                if $pixels < $min-pixels {
                    $min-pixels = $pixels;
                    $mirror-resolution = $display.preferred-mode;
                }
            }
        }
    }
    
    return False unless $mirror-resolution;
    
    my @cmd = 'xrandr';
    my $first = True;
    
    for @connected -> $display {
        @cmd.push: '--output', $display.name;
        @cmd.push: '--mode', $mirror-resolution;
        @cmd.push: '--pos', '0x0';
        @cmd.push: '--same-as', @connected[0].name unless $first;
        
        if $first {
            @cmd.push: '--primary';
            $first = False;
        }
    }
    
    my $result = run(|@cmd, :out, :err);
    return $result.exitcode == 0;
}

sub set-mono-config($primary-display?) is export {
    my @connected = get-connected-displays();
    my $primary = $primary-display // @connected.first(*.name.contains('eDP')) // @connected[0];
    
    return False unless $primary;
    
    my @cmd = 'xrandr';
    
    for @connected -> $display {
        @cmd.push: '--output', $display.name;
        
        if $display.name eq $primary.name {
            if $display.preferred-mode {
                @cmd.push: '--mode', $display.preferred-mode;
            } else {
                @cmd.push: '--auto';
            }
            @cmd.push: '--primary';
        } else {
            @cmd.push: '--off';
        }
    }
    
    my $result = run(|@cmd, :out, :err);
    return $result.exitcode == 0;
}

sub refresh-config() is export {
    # Simple refresh - turn off and on again
    my $result = run('xrandr', '--auto', :out, :err);
    return $result.exitcode == 0;
}

sub send-notification($title, $message, $urgency = 'normal') is export {
    run('notify-send', '--urgency', $urgency, $title, $message);
}
