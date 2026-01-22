## Overview

This PR introduces two independent smart contracts that track the eternal struggle between meal prep intentions and takeout reality.

## Contracts

### tupperware-graveyard-census.clar (357 lines)

A comprehensive container lifecycle tracking system that monitors:
- Container purchases and inventory management
- Status transitions (purchased → in-use → forgotten → lost)
- Odor ratings (0-10 scale) for forgotten containers
- Per-user and global statistics

**Key Features:**
- Multi-container batch registration
- Reality check scoring algorithm
- Forgotten percentage calculations
- Owner verification and access control

**Public Functions:**
- `register-container-purchase` - Batch register new containers
- `mark-container-in-use` - Activate container with contents tracking
- `report-forgotten-container` - Document forgotten items with odor ratings
- `declare-container-lost` - Mark containers as permanently lost

**Read-Only Functions:**
- `get-container-info` - Retrieve individual container details
- `get-global-stats` - System-wide statistics
- `get-user-stats` - Per-user tracking data
- `get-forgotten-percentage` - Calculate forgetfulness metrics
- `get-reality-check-score` - User success rate (0-100)

### healthy-intention-decay-curve.clar (454 lines)

Temporal analysis engine for dietary commitment patterns:
- Meal prep session tracking with confidence levels
- Breaking point detection and analytics
- DoorDash order correlation
- Wednesday failure rate calculations

**Key Features:**
- Confidence decay rate algorithms (initial → current over time)
- Day-of-week breaking point analysis
- Multi-order tracking per session
- Predictive breaking day estimation
- Wednesday curse detection

**Public Functions:**
- `start-meal-prep-session` - Initialize tracking with confidence level
- `update-confidence-level` - Record confidence decay over time
- `record-breaking-point` - Document when intentions fail
- `record-additional-order` - Track subsequent orders post-break

**Read-Only Functions:**
- `get-session-info` - Detailed session data
- `get-user-stats` - Personal failure/success rates
- `get-global-stats` - System-wide analytics
- `calculate-decay-for-session` - Confidence degradation rate
- `get-wednesday-failure-percentage` - Wednesday-specific metrics
- `predict-breaking-day` - Forecast likely failure day
- `get-reality-check` - Comprehensive user analysis

## Technical Details

**Architecture:**
- No cross-contract calls or trait dependencies
- Independent state management per contract
- Block-height based temporal tracking (144 blocks/day approximation)
- Overflow-protected arithmetic operations

**Security:**
- Owner-only access controls on all mutations
- Input validation (confidence 0-100, odor 0-10, etc.)
- Explicit error codes for all failure modes
- Protected against unauthorized modifications

**Data Structures:**
- Maps for container/session storage with composite keys
- User statistics aggregation
- Order history with guilt level tracking
- Decay history snapshots

## Testing

Both contracts pass `clarinet check` with only minor warnings about unchecked data (expected for user input strings).

**Contract Stats:**
- tupperware-graveyard-census: 357 lines, 7 error codes, 4 public functions, 6 read-only functions
- healthy-intention-decay-curve: 454 lines, 7 error codes, 4 public functions, 8 read-only functions

## Use Cases

1. **Container Accountability** - Track tupperware purchases vs. actual usage
2. **Meal Prep Analytics** - Quantify the Sunday motivation → Wednesday exhaustion pattern
3. **Reality Documentation** - Immutable proof of dietary intentions vs. outcomes
4. **Behavioral Insights** - Wednesday correlation analysis for intervention strategies

## Future Enhancements

- Cross-week streak tracking
- Seasonal pattern analysis
- Container type success rates
- Cost-benefit ROI calculations
- Social comparison features

---

**Note:** While humorous in concept, these contracts demonstrate real-world Clarity patterns including state machines, temporal tracking, statistical aggregation, and access control.
