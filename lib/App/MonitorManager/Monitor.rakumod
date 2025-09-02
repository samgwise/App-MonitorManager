unit module App::MonitorManager::Monitor;

use JSON::Fast;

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

sub find-highest-resolution($display --> Str) is export {
    # Find the highest resolution available for a single display
    return '' unless $display;
    
    # If we have available modes, find the highest one
    if $display.available-modes && +$display.available-modes {
        my $max-pixels = 0;
        my $highest-resolution = '';
        
        for $display.available-modes -> $mode {
            if $mode ~~ /(\d+)x(\d+)/ {
                my $pixels = $0.Int * $1.Int;
                if $pixels > $max-pixels {
                    $max-pixels = $pixels;
                    $highest-resolution = $mode;
                }
            }
        }
        
        # Return the highest found, or fallback to preferred mode
        return $highest-resolution || $display.preferred-mode || '';
    }
    
    # Fallback to preferred mode if no available modes
    return $display.preferred-mode || '';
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
    
    # Build a single command that sets framebuffer size, primary display, and turns off others
    my @cmd = 'xrandr';
    
    # Use the highest available resolution for the primary display
    my $primary-resolution = find-highest-resolution($primary);
    if !$primary-resolution {
        # Fallback to preferred mode or a reasonable default
        $primary-resolution = $primary.preferred-mode || '1920x1080';
    }
    
    # Set framebuffer to primary display's highest resolution to avoid screen size conflicts
    @cmd.push: '--fb', $primary-resolution;
    
    # Configure primary display with highest resolution
    @cmd.push: '--output', $primary.name;
    @cmd.push: '--mode', $primary-resolution;
    @cmd.push: '--pos', '0x0';
    @cmd.push: '--primary';
    
    # Turn off non-primary displays
    my @secondary = @connected.grep({ $_.name ne $primary.name });
    for @secondary -> $display {
        @cmd.push: '--output', $display.name, '--off';
    }
    
    my $result = run(|@cmd, :out, :err);
    return $result.exitcode == 0;
}

sub refresh-config() is export {
    # Enhanced refresh with display cycling to clear misconfigurations
    
    # Step 1: Capture current state before making changes
    my @current-displays = get-displays();
    my @connected = @current-displays.grep(*.connected);
    my @active = @current-displays.grep(*.active);
    
    # Safety check: ensure we have at least one connected display
    return False unless +@connected;
    
    # Step 2: Identify primary display to keep active during cycling
    my $primary = @active.first(*.primary) // @active.first // @connected.first;
    my @secondary = @connected.grep({ $_.name ne $primary.name });
    
    # Step 3: Cycle secondary displays off and on to clear misconfigurations
    if @secondary {
        # Turn off all secondary displays first
        my @turn-off-cmd = 'xrandr';
        for @secondary -> $display {
            @turn-off-cmd.push: '--output', $display.name, '--off';
        }
        
        my $turn-off-result = run(|@turn-off-cmd, :out, :err);
        return False unless $turn-off-result.exitcode == 0;
        
        # Brief pause to allow hardware state to settle
        sleep(0.5);
    }
    
    # Step 4: Cycle primary display
    if $primary {
        my @cycle-primary-cmd = 'xrandr';
        @cycle-primary-cmd.push: '--output', $primary.name, '--off';

        my $cycle-result = run(|@cycle-primary-cmd, :out, :err);
        if $cycle-result.exitcode == 0 {
            # Brief pause
            sleep(0.3);
        }
    }
    
    # Step 5: Restore all displays with auto configuration
    # This clears any lingering misconfigurations and restores proper state
    my $restore-result = run('xrandr', '--auto', :out, :err);
    
    # Step 6: Additional cleanup - ensure primary display is properly set
    if $restore-result.exitcode == 0 && $primary {
        # Give the auto configuration time to settle
        sleep(0.5);
        
        # Explicitly set the primary display to ensure it's marked correctly
        my @primary-cmd = 'xrandr';
        @primary-cmd.push: '--output', $primary.name, '--primary';
        
        my $primary-result = run(|@primary-cmd, :out, :err);
        # Don't fail the whole operation if primary setting fails
    }
    
    return $restore-result.exitcode == 0;
}

sub send-notification($title, $message, $urgency = 'normal') is export {
    run('notify-send', '--urgency', $urgency, $title, $message);
}

# State file management for role cycling
my $STATE-FILE = '/tmp/monitor-manager-state.json';

sub load-monitor-state() is export {
    # Load monitor state from transient file
    return {} unless $STATE-FILE.IO.e;
    
    try {
        my $json-content = slurp($STATE-FILE);
        return from-json($json-content) // {};
        CATCH {
            default {
                # If file is corrupted or unreadable, return empty state
                return {};
            }
        }
    }
}

sub save-monitor-state(%state) is export {
    # Save monitor state to transient file
    try {
        my $json-content = to-json(%state);
        spurt($STATE-FILE, $json-content);
        return True;
        CATCH {
            default {
                return False;
            }
        }
    }
}

sub get-display-cycle-order(@displays) is export {
    # Get consistent cycling order for displays
    # Sort by name to ensure predictable order
    my @connected = @displays.grep(*.connected);
    return @connected.sort(*.name);
}

sub find-next-primary-display(@displays, $current-primary?) is export {
    # Find the next display in cycling order
    my @cycle-order = get-display-cycle-order(@displays);
    return @cycle-order[0] unless $current-primary;
    
    # Find current position and get next
    my $current-index = @cycle-order.first(*.name eq $current-primary.name, :k);
    return @cycle-order[0] unless $current-index.defined;
    
    my $next-index = ($current-index + 1) % @cycle-order.elems;
    return @cycle-order[$next-index];
}

sub cycle-display-role() is export {
    # Main role cycling function
    my @displays = get-displays();
    my @connected = @displays.grep(*.connected);
    my @active = @displays.grep(*.active);
    
    return False unless +@connected;
    
    # Load current state
    my %state = load-monitor-state();
    
    # Determine current scenario
    my $layout = analyze-display-layout(@displays);
    my $current-primary = find-primary-display(@displays);
    
    if $layout<type> eq 'single' || +@connected == 1 {
        # Mono setup: cycle which display is active
        return cycle-mono-display-role(@displays, %state);
    } else {
        # Multi-monitor setup: cycle which display is primary
        return cycle-multi-display-role(@displays, %state, $current-primary);
    }
}

sub cycle-mono-display-role(@displays, %state) is export {
    # Cycle active display in mono setup
    my @connected = @displays.grep(*.connected);
    return False unless +@connected > 1;  # Need at least 2 displays to cycle
    
    my $current-active = @displays.first(*.active);
    my $next-primary = find-next-primary-display(@displays, $current-active);
    
    # Update state tracking
    %state<last-mono-primary> = $next-primary.name;
    %state<last-cycle-time> = time;
    save-monitor-state(%state);
    
    # Configure mono setup with new primary
    return set-mono-config($next-primary);
}

sub cycle-multi-display-role(@displays, %state, $current-primary?) is export {
    # Cycle primary display in multi-monitor setup
    my @connected = @displays.grep(*.connected);
    return False unless +@connected > 1;
    
    my $next-primary = find-next-primary-display(@displays, $current-primary);
    
    # Update state tracking
    %state<last-multi-primary> = $next-primary.name;
    %state<last-cycle-time> = time;
    save-monitor-state(%state);
    
    # Determine current layout and maintain it
    my $layout = analyze-display-layout(@displays);
    
    if $layout<type> eq 'extended' {
        # Maintain extended layout but change primary
        return set-extended-config-with-primary($next-primary);
    } elsif $layout<type> eq 'mirrored' {
        # Maintain mirror layout but change primary
        return set-mirror-config-with-primary($next-primary);
    } else {
        # Default to extended layout
        return set-extended-config-with-primary($next-primary);
    }
}

sub set-extended-config-with-primary($primary-display) is export {
    # Set up extended display configuration with specific primary
    my @connected = get-connected-displays();
    return False unless @connected > 1;
    
    my @cmd = 'xrandr';
    my $x-offset = 0;
    
    # Sort displays so primary comes first, others follow in order
    my @ordered = @connected.sort({ $_.name eq $primary-display.name ?? 0 !! 1, $_.name });
    
    for @ordered -> $display {
        @cmd.push: '--output', $display.name;
        
        if $display.preferred-mode {
            @cmd.push: '--mode', $display.preferred-mode;
        } else {
            @cmd.push: '--auto';
        }
        
        @cmd.push: '--pos', "{$x-offset}x0";
        
        # Set primary display
        if $display.name eq $primary-display.name {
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

sub set-mirror-config-with-primary($primary-display) is export {
    # Set up mirror configuration with specific primary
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
    
    for @connected -> $display {
        @cmd.push: '--output', $display.name;
        @cmd.push: '--mode', $mirror-resolution;
        @cmd.push: '--pos', '0x0';
        
        # Set primary display
        if $display.name eq $primary-display.name {
            @cmd.push: '--primary';
        } else {
            @cmd.push: '--same-as', $primary-display.name;
        }
    }
    
    my $result = run(|@cmd, :out, :err);
    return $result.exitcode == 0;
}

# Projector and scaling functionality
sub find-xga-compatible-displays(@displays) is export {
    # Find displays that support 1024x768 (XGA) resolution
    return @displays.grep({ $_.connected && '1024x768' (elem) $_.available-modes });
}

sub detect-projector-scenario(@displays --> Hash) is export {
    my @connected = @displays.grep(*.connected);
    return { type => 'none', displays => [] } if @connected.elems < 2;
    
    # Look for common projector patterns:
    # 1. One high-res display (laptop) + one low-res display (projector)
    # 2. Display with 1024x768 available (likely projector compatible)
    
    my @high-res = @connected.grep({ $_.preferred-mode && $_.preferred-mode ~~ /(\d+)x(\d+)/ && $0.Int * $1.Int >= 1920*1080 });
    my @xga-capable = find-xga-compatible-displays(@connected);
    my @low-res = @connected.grep({ $_.preferred-mode && $_.preferred-mode ~~ /(\d+)x(\d+)/ && $0.Int * $1.Int <= 1024*768 });
    
    if @high-res && (@low-res || @xga-capable.elems > 1) {
        return {
            type => 'projector-scenario',
            laptop => @high-res[0],
            projector => @low-res[0] // @xga-capable.first({ $_.name ne @high-res[0].name }),
            all-displays => @connected,
            scaling-options => <native scale-down scale-up>
        };
    }
    
    return { type => 'standard', displays => @connected };
}

sub set-projector-native-config() is export {
    # Set both displays to 1024x768 for native XGA matching
    my @connected = get-connected-displays();
    my %scenario = detect-projector-scenario(@connected);
    
    return False unless %scenario<type> eq 'projector-scenario';
    
    my @cmd = ('xrandr');
    
    # Set laptop to 1024x768
    if %scenario<laptop> && '1024x768' (elem) %scenario<laptop>.available-modes {
        @cmd.push: '--output', %scenario<laptop>.name;
        @cmd.push: '--mode', '1024x768';
        @cmd.push: '--primary';
    }
    
    # Set projector to 1024x768 and mirror
    if %scenario<projector> {
        @cmd.push: '--output', %scenario<projector>.name;
        @cmd.push: '--mode', '1024x768';
        @cmd.push: '--same-as', %scenario<laptop>.name;
    }
    
    my $result = run(|@cmd, :out, :err);
    return $result.exitcode == 0;
}

sub set-projector-scale-down-config() is export {
    # Keep laptop at high-res, scale down content for projector
    my @connected = get-connected-displays();
    my %scenario = detect-projector-scenario(@connected);
    
    return False unless %scenario<type> eq 'projector-scenario';
    
    my @cmd = ('xrandr');
    my $laptop = %scenario<laptop>;
    my $projector = %scenario<projector>;
    
    # Keep laptop at preferred resolution
    if $laptop {
        @cmd.push: '--output', $laptop.name;
        @cmd.push: '--mode', $laptop.preferred-mode;
        @cmd.push: '--primary';
    }
    
    # Set projector to scale from laptop resolution
    if $projector {
        my $projector-mode = '1024x768';
        if $projector-mode (elem) $projector.available-modes {
            @cmd.push: '--output', $projector.name;
            @cmd.push: '--mode', $projector-mode;
            @cmd.push: '--scale-from', $laptop.preferred-mode;
            @cmd.push: '--same-as', $laptop.name;
        }
    }
    
    my $result = run(|@cmd, :out, :err);
    return $result.exitcode == 0;
}

sub set-projector-scale-up-config() is export {
    # Run both at XGA resolution, but scale up laptop display
    my @connected = get-connected-displays();
    my %scenario = detect-projector-scenario(@connected);
    
    return False unless %scenario<type> eq 'projector-scenario';
    
    my @cmd = ('xrandr');
    my $laptop = %scenario<laptop>;
    my $projector = %scenario<projector>;
    
    # Set laptop to scale up from 1024x768 to its native resolution
    if $laptop {
        @cmd.push: '--output', $laptop.name;
        @cmd.push: '--mode', $laptop.preferred-mode;
        @cmd.push: '--scale-from', '1024x768';
        @cmd.push: '--primary';
    }
    
    # Set projector to native 1024x768
    if $projector {
        @cmd.push: '--output', $projector.name;
        @cmd.push: '--mode', '1024x768';
        @cmd.push: '--same-as', $laptop.name;
    }
    
    my $result = run(|@cmd, :out, :err);
    return $result.exitcode == 0;
}

sub get-projector-status(@displays --> Hash) is export {
    my %scenario = detect-projector-scenario(@displays);
    my %status = (
        scenario-detected => %scenario<type> eq 'projector-scenario',
        laptop-display => %scenario<laptop>.?name // 'none',
        projector-display => %scenario<projector>.?name // 'none',
        xga-compatible => +find-xga-compatible-displays(@displays),
        scaling-options => %scenario<scaling-options> // []
    );
    
    if %scenario<laptop> {
        %status<laptop-native-res> = %scenario<laptop>.preferred-mode;
        %status<laptop-supports-xga> = '1024x768' (elem) %scenario<laptop>.available-modes;
    }
    
    if %scenario<projector> {
        %status<projector-native-res> = %scenario<projector>.preferred-mode;
    }
    
    return %status;
}
