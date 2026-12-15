// Defects put in on purpose (run.mjs --plant): each breaks one thing the tests say they check. `red` is the line that must appear.
const ROW = 'GOMGRowText.h', STORE = 'GOMGStore.cpp', PLACES = 'GOMGPlaces.cpp';
export const PLANTS = [
  { name: "1.1.1's row: what doesn't fit beside the name is cut, front first", red: "a row that doesn't say all it must",
    change: { [ROW]: [['\t\t// beside the name: only when all of the words fit', `\t\t{
			FString Ln = Join(What, Dist);
			int32 Cut;
			while (SmallFont(Ln) > SideMax && (Cut = Ln.Find(Sep)) != INDEX_NONE) Ln = Ln.Mid(Cut + FCString::Strlen(Sep));
			L.Side = Ln; L.NameW = Room(Ln);
			return L;
		}
		// beside the name: only when all of the words fit`]] } },
  { name: 'the height goes when the name needs the room', red: 'how far up or down went',
    change: { [ROW]: [['L.Under = bBoth ? What : Join(What, Height);', 'L.Under = What;']] } },
  { name: "an item the game can't name comes out as ?", red: "blank when the game can't give the class",
    change: { [PLACES]: [['return FText::FromString(GOMG_PATHS[PathIndex].English);', 'return FText::FromString(TEXT("?"));']] } },
  { name: 'a pod that needs power says it opens free', red: "a pod that needs power doesn't say how much",
    change: { [PLACES]: [['if (P.Aux0 == 2)\n', 'if (P.Aux0 == 3)\n']] } },
  { name: 'a tape without its name', red: 'a row with no name',
    change: { [PLACES]: [['if (Key == TEXT("tapes")) return PathName(P.Aux1, true);', 'if (Key == TEXT("tapes")) return FText();']] } },
  { name: 'a search only finds words in the row\'s own order', red: "a hard drive isn't found by its words",
    change: { [ROW]: [['for (const FString& W : Words) if (!Text.Contains(W)) return false;\n\t\treturn true;', 'return Text.Contains(Search);']] } },
  { name: "a search knows small letters only from A to Z", red: 'capitals count in Russian',
    change: { [ROW]: [['return FText::FromString(S).ToLower().ToString();', 'return S.ToLower();']] } },
  { name: 'a second death is ignored', red: "a second death doesn't replace the first",
    change: { [STORE]: [['if (!IsPlace(Spot)) return false;\n\t\tW.bDied', 'if (!IsPlace(Spot) || W.bDied) return false;\n\t\tW.bDied']] } },
  { name: 'going back leaves the death', red: "going back doesn't clear the death",
    change: { [STORE]: [['if (Trip == ETrip::Death) { ForgetDeath(W); return; }', 'if (Trip == ETrip::Death) return;']] } },
  { name: 'the trip to where you died takes the Return spot', red: 'the old Return spot is lost by the trip to where you died',
    change: { [STORE]: [['if (Trip == ETrip::Death) { ForgetDeath(W); return; }', 'if (Trip == ETrip::Death) ForgetDeath(W);']] } },
  { name: "another world shows this one's death", red: 'a death in one world shows in another',
    change: { [STORE]: [['\t\tW.bDied = true;\n', '\t\tW.bDied = true;\n\t\tfor (auto& P : GWorlds) P.Value.bDied = true;\n']] } },
  { name: 'a death is never written', red: "a death doesn't survive leaving and loading the world",
    change: { [STORE]: [['\t\t\tif (W.bDied)\n', '\t\t\tif (false)\n']] } },
  { name: 'a damaged death counts as one', red: 'a damaged death is taken for one',
    change: { [STORE]: [['FVector Spot, Things;', 'FVector Spot(0, 0, 0), Things;'], ['&& ReadPoint(*D, TEXT("spot"), Spot))', '&& (ReadPoint(*D, TEXT("spot"), Spot) || true))']] } },
  { name: "1.1.1's ticks aren't read", red: "1.1.1's file: ticks",
    change: { [STORE]: [['\t\t\t\tStringSet(*WO, TEXT("found"), W.Found);\n', '']] } },
  { name: 'the file moves to version 3', red: "the file's version moved",
    change: { 'GOMGStore.h': [['FileVersion = 2,', 'FileVersion = 3,']] } },
];

// ── the line in the box (GOMGLine.h, and GOMGClient.cpp's SubmitLine) ──
const LINE = 'GOMGLine.h', CLIENT = 'GOMGClient.cpp';
const line = (name, red, change) => PLANTS.push({ name, red, change });
line("1.2.0's rule: only three numbers, only behind /tp", "two numbers aren't taken for coordinates", { [LINE]: [['if (R.Num >= 2) R.Is = EIs::Numbers;', 'if (bTp && R.Num == 3) R.Is = EIs::Numbers;']] });
line("1.2.0's commas: every one is a gap", 'two numbers are read wrong', { [LINE]: [['if (bMark && IsThousand(S, i)) { ++i; Take(); }', '']] });
line('499,467 is one number', "two numbers aren't taken for coordinates", { [LINE]: [['!IsDigit(S, i - 2) && At(S, i - 2)', 'At(S, i - 2)']] });
line('one number is enough', 'something to look for became a trip', { [LINE]: [['if (R.Num >= 2) R.Is', 'if (R.Num >= 1) R.Is']] });
line('words behind the numbers are passed over', 'something to look for became a trip', { [LINE]: [['bCommas, R.V[R.Num])) return R;', 'bCommas, R.V[R.Num])) break;']] });
line('two lines of a list are a pair', 'something to look for became a trip', { [LINE]: [["&& (bTp || R.Num == 0)", '']] });
line("the game's own label isn't skipped", "two numbers aren't taken for coordinates", { [LINE]: [["if (S[i] == TEXT(':')) return", "if (S[i] == TEXT('#')) return"]] });
line('only English digits', "two numbers aren't taken for coordinates", { [LINE]: [['C >= 0x06F0 && C <= 0x06F9', 'false']] });
line('a dot is always a decimal point', 'two numbers are read wrong', { [LINE]: [['bool bDots = !bTp,', 'bool bDots = false,']] });
line('a dot is always a thousand', 'three numbers are read wrong', { [LINE]: [['bool bDots = !bTp,', 'bool bDots = true,']] });
line("a /tp line that can't be read is searched for", "a /tp line that can't be read passes", { [LINE]: [['R.Is = EIs::Wrong; }', '}']] });
line('metres are rounded, not cut off', "a place isn't found by the numbers the game prints", { [LINE]: [['(int64)((Cm - .5) / 100.0) == Metres || (int64)((Cm + .5) / 100.0) == Metres', '(int64)std::floor(Cm / 100.0 + .5) == Metres']] });
line('a place on the edge of a metre is known by one number only', "a place isn't found by the numbers the game prints", { [LINE]: [['(int64)((Cm - .5) / 100.0) == Metres || (int64)((Cm + .5) / 100.0) == Metres', '(int64)(Cm / 100.0) == Metres']] });
line('a place without a landing is gone to', "a place without a landing isn't looked for from the sky", { [LINE]: [[' && !GOMGPlaces::HasNoLanding(i)) Out', ') Out']] });
line('of two on top of each other the lower one', 'the wrong one, or nothing said', { [LINE]: [['if (Z > GOMGPlaces', 'if (Z < GOMGPlaces']] });
line('of two on top of each other, and not a word', 'the wrong one, or nothing said', { [LINE]: [['Low > 500.0', 'Low > 5e9']] });
line('no height is height 0', "two numbers without a height don't look for the ground from the sky", { [LINE]: [['T.bSky = R.bSky || R.Num == 2;', 'T.bSky = R.bSky;']] });
line('nobody says there was no height', 'nobody says that no height was given', { [CLIENT]: [['FText::FromString(Near.IsEmpty() ? T.Label : Near), T.After);', 'FText::FromString(Near.IsEmpty() ? T.Label : Near));']] });
line("a place's two numbers go to the ground above it", "a place's two numbers don't go to its checked landing", { [CLIENT]: [['bHint ? &Hint : nullptr, GOMGServer::FlagsFor(Index)', 'nullptr, GOMGServer::FlagsFor(Index) | GOMGFlags::FromSky']] });
line('the request forgets to look from the sky', "two numbers without a height don't look for the ground from the sky", { [CLIENT]: [['(T.bSky ? GOMGFlags::FromSky : 0)', '0']] });

// ── the doggos (doggo_tests.cpp) ──
const DOG = 'GOMGDoggos.cpp', DOGME = 'GOMGDoggosClient.cpp', WORDS = 'GOMGDoggoText.h', NET = 'GOMGDoggoRCO.cpp', PANEL = 'SGOMGPanel.cpp';
const doggo = (name, red, change) => PLANTS.push({ suite: 'doggos', name, red, change });
// the list
doggo('a wild doggo is listed', 'a wild doggo is in the list', { [DOG]: [['!C->IsAliveAndWell() || !C->IsTamed()) continue;', '!C->IsAliveAndWell()) continue;']] });
doggo('a dead doggo is listed', 'a dead doggo is in the list', { [DOG]: [['!IsDoggo(C) || !C->IsAliveAndWell() || !C->IsTamed()) continue;', '!IsDoggo(C) || !C->IsTamed()) continue;']] });
doggo('any tame animal counts as a doggo', 'another animal is in the list', { [DOG]: [['if (K->GetFName() == Doggo) return true;\n\t\treturn false;', 'if (K->GetFName() == Doggo) return true;\n\t\treturn true;']] });
doggo("one without a name shows the game's leftover word", "a doggo without a name shows the game's leftover word", { [DOG]: [['return Name.Equals(Leftover) ? FString() : Name;', 'return Name;']] });
doggo('of two by one name the first comes', 'of two by one name, the wrong one came', { [DOG]: [['IsDoggo(C) && C->GetName() == Id)', 'IsDoggo(C) && (C->GetName() == Id || NameGiven(C) == TEXT("Rex")))']] });
doggo('not nearest first', "the list isn't nearest first", { [WORDS]: [['if (bMe) Out.StableSort(', 'if (false) Out.StableSort(']] });
doggo("a doggo's search knows small letters only from A to Z", "capitals count in a doggo's Russian name", { [WORDS]: [['return GOMGRows::Lower(NameOf(D) + TEXT(" ") + Kind() + TEXT(" ") + Heading() + TEXT(" ") + RegionAt(D.At));', 'return (NameOf(D) + TEXT(" ") + Kind() + TEXT(" ") + Heading() + TEXT(" ") + RegionAt(D.At)).ToLower();']] });
doggo("a doggo's search takes only words in the row's order", "a doggo isn't found by its name and region together", { [WORDS]: [['GOMGRows::Matches(SearchText(L[i]), Filter)', 'SearchText(L[i]).Contains(Filter)']] });
doggo('a heading with nothing under it', 'a heading over no doggos', { [PANEL]: [['\tfor (int32 i : GOMGDoggoText::Order(Dogs, Filter, Me, bMe))\n\t{\n\t\tif (!bAny)', '\tHead(*GOMGDoggoText::Heading()); bAny = true;\n\tfor (int32 i : GOMGDoggoText::Order(Dogs, Filter, Me, bMe))\n\t{\n\t\tif (!bAny)']] });
doggo('the whole list in one message', 'a list message too big for the network', { [DOG]: [['AtOnce = 50;', 'AtOnce = 5000;']] });
doggo('the second part of a long list replaces the first', 'of many doggos some got lost on the way', { [DOGME]: [['if (bFirst) GComing.Reset();', 'GComing.Reset();']] });
doggo('doggos among the map places too', 'a doggo among the map places, in Nearest or in Found', { [PANEL]: [['\t// Nearest, on top: the nearest places on the layers ticked on\n', '\tfor (const FGOMGDoggo& D : GOMGDoggos::List()) Add(FGOMGRow::EKind::Doggo, INDEX_NONE, 0, false, TEXT("dog:") + D.Id)->Doggo = D.Id;\n']] });
// the row and the words
doggo('the heading stays English', "the heading isn't in the game's language", { [WORDS]: [['return One.Equals(TEXT("Lizard Doggo")) ? FString(TEXT("Doggos")) : One;', 'return TEXT("Doggos");']] });
doggo('the row forgets the button', "a doggo's row runs into its button", { [WORDS]: [['LeadW + BringW + BringGap, false, NameFont', 'LeadW, false, NameFont']] });
doggo('the row without its region', "a doggo's row without its region", { [WORDS]: [['GOMGRows::Lay(NameOf(D), RegionAt(D.At), true,', 'GOMGRows::Lay(NameOf(D), FString(), true,']] });
// what a click does
doggo("a click on a doggo's row takes you somewhere", "a click on a doggo's row takes YOU somewhere", { [PANEL]: [
  ['if (Row->Kind == FGOMGRow::EKind::Doggo) { RebuildPrompts(); return; }   // no trip', 'if (Row->Kind == FGOMGRow::EKind::Doggo) { Go(Row); return; }   // no trip'],
  ["\telse if (Row->Kind != FGOMGRow::EKind::Spot) return;   // a doggo's row takes you nowhere\n", ''],
  ['R->Kind = FGOMGRow::EKind::Doggo; R->Doggo', 'R->Kind = FGOMGRow::EKind::Doggo; R->Index = 0; R->Doggo']] });
doggo("a click on a doggo's row brings it", 'a click on its row', { [PANEL]: [['if (Row->Kind == FGOMGRow::EKind::Doggo) { RebuildPrompts(); return; }', 'if (Row->Kind == FGOMGRow::EKind::Doggo) { BringDoggo(Row); return; }']] });
doggo("a line in the box leaves last time's ring", 'a line in the box and a ring on a doggo: which one is Enter for?', { [PANEL]: [['\tFocusKey.Reset();   // Enter is for the line: the ring of last time would say otherwise\n', '']] });
doggo('the line in the box wins over the row', 'Enter on a doggo with a line in the box goes somewhere else', { [PANEL]: [['\tconst TSharedPtr<FGOMGRow> F = Focused();\n\tif (!F.IsValid())\n\t{\n\t\tconst FString Text = Search->GetText().ToString();\n', '\tconst FString Text = Search->GetText().ToString();\n\tconst TSharedPtr<FGOMGRow> F = Focused();\n\tif (!F.IsValid() || GOMGClient::IsLine(Text))\n\t{\n']] });
doggo('Enter does nothing on it', "Enter on a doggo's row doesn't bring it", { [PANEL]: [['\telse if (F->Kind == FGOMGRow::EKind::Doggo) BringDoggo(F);\n', '']] });
doggo('the arrows pass it by', "the arrows don't reach a doggo's row", { [PANEL]: [['return K != FGOMGRow::EKind::Head && K != FGOMGRow::EKind::Note;', 'return K != FGOMGRow::EKind::Head && K != FGOMGRow::EKind::Note && K != FGOMGRow::EKind::Doggo;']] });
// every refusal, taken out one at a time
doggo("you're dead and it comes", "you're dead", { [DOG]: [['if (!Body || !Body->IsAliveAndWell() || Body->IsRagdolled())', 'if (!Body || Body->IsRagdolled())']] });
doggo("you're knocked over and it comes", "you're knocked over", { [DOG]: [['!Body->IsAliveAndWell() || Body->IsRagdolled())', '!Body->IsAliveAndWell())']] });
doggo("you're driving and it comes", "you're driving", { [DOG]: [['\t\tif (Body->IsDrivingVehicle()) return EGOMGBring::YouInVehicle;\n', '']] });
doggo('your pawn is a vehicle and that says you are dead', 'your pawn is a vehicle', { [DOG]: [['if (Cast<AFGDriveablePawn>(Pawn)) return EGOMGBring::YouInVehicle;', '']] });
doggo("you're falling and it comes", "you're falling", { [DOG]: [['if (Move->IsFalling() || Move->IsFlying())', 'if (Move->IsFlying())'], ['return Move->IsMovingOnGround() ?', 'return Move->IsMovingOnGround() || Move->IsFalling() ?']] });
doggo("you're flying and it comes", "you're flying", { [DOG]: [['if (Move->IsFalling() || Move->IsFlying())', 'if (Move->IsFalling())'], ['return Move->IsMovingOnGround() ?', 'return Move->IsMovingOnGround() || Move->IsFlying() ?']] });
doggo("you're swimming and it comes", "you're swimming", { [DOG]: [['if (Move->IsSwimming()) return EGOMGBring::YouSwimming;', ''], ['return Move->IsMovingOnGround() ?', 'return Move->IsMovingOnGround() || Move->IsSwimming() ?']] });
doggo("you're on a ladder and it comes", "you're on a ladder", { [DOG]: [['return Move->IsMovingOnGround() ? EGOMGBring::Here : EGOMGBring::YouNotStanding;', 'return EGOMGBring::Here;']] });
doggo('a dead one is moved', "it's dead", { [DOG]: [['!Doggo->IsAliveAndWell() ? EGOMGBring::ItsDead : !Doggo->IsTamed()', '!Doggo->IsTamed()']] });
doggo('one gone wild is moved', "it's wild again", { [DOG]: [[': !Doggo->IsTamed() ? EGOMGBring::ItsWild', '']] });
doggo('one that is gone: nothing is said', "it's gone", { [DOG]: [['if (!Doggo) { SendList(Rco); Answer(Rco, RequestId, EGOMGBring::ItsGone, FVector::ZeroVector); return; }', 'if (!Doggo) return;']] });
doggo('one that is knocked over is moved', "it's knocked over", { [DOG]: [[': Doggo->IsRagdolled() ? EGOMGBring::ItsDown', '']] });
doggo('one in other hands is moved', 'another player has it in hand', { [DOG]: [[': InOtherHands(W, Doggo, PC) ? EGOMGBring::ItsHandled : EGOMGBring::Here;', ': EGOMGBring::Here;']] });
doggo('a player far away keeps it for ever', 'a player far away keeps it from coming', { [DOG]: [['&& FVector::Dist(Ch->GetActorLocation(), Doggo->GetActorLocation()) < 500.0', '']] });
doggo('your window is open and it comes', "one of the game's windows is open", { [DOGME]: [['if (You->IsInteractWidgetOpen())', 'if (false)']] });
doggo('guests are off and a guest brings one', 'guests off', { [NET]: [['if (!FGamesOMGTeleportModule::AllowGuests() &&', 'if (false &&']] });
doggo('guests are off and the host is refused too', "guests are off and the host can't bring one either", { [NET]: [['&& !GetOwnerPlayerController()->IsLocalController())', ')']] });
doggo("the game refuses and it's called moved", 'the game refuses', { [DOG]: [['if (!Doggo->TeleportTo(Middle, Face, false, false)) return false;', 'Doggo->TeleportTo(Middle, Face, false, false);']] });
// no room beside you
doggo('no look whether there is space for it', 'no room beside you', { [DOG]: [['if (W->OverlapBlockingTestByChannel(', 'if (false && W->OverlapBlockingTestByChannel(']] });
doggo('behind a wall is fine', 'no room beside you', { [DOG]: [['if (W->LineTraceSingleByChannel(Hit, You->GetPawnViewLocation(), Seen, ECC_Visibility, Ignoring())\n\t\t\t\t|| Solid(You->GetActorLocation(), Middle, Hit))', 'if (false)']] });
doggo('behind glass is fine', 'in sight, and behind something solid', { [DOG]: [['|| Solid(You->GetActorLocation(), Middle, Hit))', ')']] });
doggo('out of sight is fine', 'nothing solid, and out of sight', { [DOG]: [['if (W->LineTraceSingleByChannel(Hit, You->GetPawnViewLocation(), Seen, ECC_Visibility, Ignoring())\n\t\t\t\t|| Solid(', 'if (Solid(']] });
doggo('no look for an edge', 'put one step from an edge', { [DOG]: [['if (NearEdge(At)) { ++Edge; return false; }', '']] });
doggo('a level below or above is fine', 'the ground 1.2 m down all round', { [DOG]: [['constexpr double SameLevel = 100.0;', 'constexpr double SameLevel = 250.0;']] });
doggo('the game says falling, so you are', 'standing there after a load counts as being in the air', { [DOG]: [['return OnAFloor(PC->GetWorld(), Body) ? EGOMGBring::Here : EGOMGBring::YouInAir;', 'return EGOMGBring::YouInAir;']] });
doggo('landing counts as standing', "you're about to land", { [DOG]: [['\t\tif (FVector::Dist(Body->GetCharacterMovement()->Velocity, FVector::ZeroVector) > 50.0) return false;\n', '']] });
doggo('a rock face is floor', 'a rock face', { [DOG]: [['if (Hit.ImpactNormal.Z < FlatEnoughZ) { ++Steep; return false; }', '']] });
doggo('a conveyor belt is floor', 'conveyor belts all round', { [DOG]: [['|| Cast<AFGBuildableConveyorBase>(Hit.GetActor())', '']] });
doggo("a truck's roof is floor", "on a truck's roof", { [DOG]: [['if (Cast<APawn>(Hit.GetActor()) || ', 'if (']] });
doggo("the sleeping doggo's own collision is asked", "the button doesn't bring it", { [DOG]: [
  ['\t\t\tconst UCapsuleComponent* Cap = You->GetCapsuleComponent();\n\t\t\treturn W->LineTrace', '\t\t\tconst UCapsuleComponent* Cap = Doggo->GetCapsuleComponent();\n\t\t\treturn W->LineTrace']] });
doggo('a tool in your hand is a wall', 'a tool in your hand', { [DOG]: [['for (const AActor* A : Worn) P.AddIgnoredActor(A);', '']] });
doggo('16 m off will do', 'not 1.5 to 4 m from you', { [DOG]: [['{ 200.0, 250.0, 300.0, 150.0, 350.0, 400.0 }', '{ 200.0, 250.0, 300.0, 150.0, 350.0, 400.0, 900.0, 1600.0 }']] });
// the move
doggo('it keeps the speed it had', 'a falling doggo keeps its speed', { [DOG]: [['\t\tMove->StopMovementImmediately();\n\t\tconst bool bAsleep', '\t\tconst bool bAsleep'], ['\t\tMove->StopMovementImmediately();\n\t\t// on its feet', '\t\t// on its feet'], ['Move->SetMovementMode(bAsleep ? MOVE_None : MOVE_Walking);', '']] });
doggo("it's put down with a little fall", 'pays for an old one', { [DOG]: [['Move->SetMovementMode(bAsleep ? MOVE_None : MOVE_Walking);', '']] });
doggo('it goes on with its walk', 'it goes on with its old walk', { [DOG]: [['if (AController* Mind = Doggo->GetController()) Mind->StopMovement();', '']] });
doggo('on a slope it goes into the ground', "on a slope it's put into the ground", { [DOG]: [['H + RestsAt + R * (1.0 / Hit.ImpactNormal.Z - 1.0)', 'H + RestsAt']] });
// after it
doggo('it dies after the move and nobody looks', "it died after the move and you're told it's here", { [DOG]: [['const EGOMGBring Result = !bAlive ? EGOMGBring::Died\n\t\t\t\t: ', 'const EGOMGBring Result = ']] });
doggo('"is here" at once', '"is here" before anybody looked again', { [DOG]: [['constexpr double LookAgain = 1.0;', 'constexpr double LookAgain = 0.0;']] });
doggo('it strays and nobody looks', "it's 30 m off and you're told it's here", { [DOG]: [['FVector::Dist2D(Now, M.Put) > GOMGDoggoText::Beside || FMath::Abs(Now.Z - M.Put.Z) > 300.0 ? EGOMGBring::Strayed : EGOMGBring::Here', 'EGOMGBring::Here']] });
doggo('the answer comes while it is still falling', 'over an edge', { [DOG]: [['constexpr double LandBy = 5.0;', 'constexpr double LandBy = 0.0;']] });
// other players, versions and worlds
doggo('a guest on 1.2 is sent the doggo object', "a guest whose game doesn't know the doggo object is sent one", { [DOG]: [['.Compare(FVersion(KnowsDoggos[0], KnowsDoggos[1], KnowsDoggos[2])) < 0) continue;', '.Compare(FVersion(1, 0, 0)) < 0) continue;']] });
doggo('the game hands the doggo object to everybody', 'the game may hand the doggo object to everybody by itself', { 'GOMGDoggoRCO.h': [['const override { return false; }', 'const override { return true; }']] });
doggo('two at once', 'two at once', { [NET]: [['if (T - LastBringTime < 0.4)', 'if (false)']], [DOG]: [['if (M.Rco.Get() == Rco || M.Id == Id)', 'if (M.Id == Id)']] });
doggo('two players pull at one doggo', 'two players pull at one doggo', { [DOG]: [['if (M.Rco.Get() == Rco || M.Id == Id)', 'if (M.Rco.Get() == Rco)']] });
doggo("the last world's answer is shown in this one", 'another world, and a word about the last one', { [DOGME]: [['if (RequestId != GBringing.Id) return;', '']] });
doggo("the last world's doggos are listed in this one", "another world still lists the last one's doggos", { [DOGME]: [['\t\tGList.Reset();\n\t\tGComing.Reset();\n\t\tGBringing', '\t\tGBringing']] });
doggo('a doggo in places.json', 'something about a doggo is in places.json', { [DOGME]: [['\t\tGBringing.Id = GNextBring++;\n', '\t\tGBringing.Id = GNextBring++;\n\t\tGOMGStore::SetNote(GOMGClient::World(), D->Id, Name);\n']] });
doggo('no answer, and the button stays off', 'no answer, and it waits for ever', { [DOGME]: [['constexpr double GiveUp = 20.0;', 'constexpr double GiveUp = 1e9;']] });

// ── what hurts where you land (GOMGHurts.cpp, its table), and which way you look (GOMGFacing.h) ──
const HURT = 'GOMGHurts.cpp', TABLE = 'GOMGHurts.inl', FACE = 'GOMGFacing.h';
line('radiation only in the bar', "the row doesn't say", { [HURT]: [['\t\tif (H.What & Radiation) O = GOMGRows::Join(O, ', '\t\tif (false) O = GOMGRows::Join(O, ']] });
PLANTS[PLANTS.length - 1].red = "the row is red for something that doesn't hurt, or isn't for what does";
line('gas and radiation: the second one goes', 'the row leaves something out that hurts', { [HURT]: [['O = GOMGRows::Join(O, GOMGPlaces::GameText(', 'O = !O.IsEmpty() ? O : GOMGRows::Join(O, GOMGPlaces::GameText(']] });
line('a row is red for a drop too', "the row is red for something that doesn't hurt, or isn't for what does", { [HURT]: [['\t\tif (H.What & Gas) O = TEXT("Gas");', '\t\tif (H.What & (Gas | Drop)) O = TEXT("Gas");']] });
line('no mask against spores', "the bar doesn't say what to wear", { [HURT]: [['(GOMGHurts::Gas | GOMGHurts::Spores)) A.Add(GameName(GAS_MASK));', 'GOMGHurts::Gas) A.Add(GameName(GAS_MASK));']] });
line('mask and suit swapped', "the bar doesn't say what to wear", { [HURT]: [['A.Add(GameName(GAS_MASK));', 'A.Add(GameName(HAZMAT)); if (false) A.Add(TEXT(""));'], ['if (H.What & GOMGHurts::Radiation) A.Add(GameName(HAZMAT));', 'if (H.What & GOMGHurts::Radiation) A.Add(GameName(GAS_MASK));']] });
line('the bar keeps the spores to itself', "the bar doesn't say what you land in", { [HURT]: [['\t\tif (H.What & GOMGHurts::Spores) A.Add(TEXT("a spore cloud"));\n', '']] });
line('the last creature of the table is forgotten', "a creature that's near isn't named", { [HURT]: [['\t\tfor (int32 B = 0; B < (int32)UE_ARRAY_COUNT(GOMG_BEASTS); ++B)\n\t\t{', '\t\tfor (int32 B = 0; B + 1 < (int32)UE_ARRAY_COUNT(GOMG_BEASTS); ++B)\n\t\t{']] });
line('night creatures look like day ones', "a creature of the night isn't marked", { [HURT]: [['(bNight ? TEXT(" (at night)") : TEXT(""))', 'TEXT("")']] });
line('the drop is left out', "the drop isn't in the bar", { [HURT]: [['\t\tif (H.What & Drop) O = A_DROP;\n', '']] });
line('deep water is left out', "the deep water isn't in the bar", { [HURT]: [['\t\tif (H.What & DeepWater) O', '\t\tif (false) O']] });
line('gas close by is left out', "the clouds close by aren't in the bar", { [HURT]: [['else if (H.What & GasAround) O', 'else if (false) O']] });
line('the arrival line lists the creatures', 'the arrival line lists creatures, or forgets the drop', { [HURT]: [['return Then(Harms, (H.What & Drop) ? FString(A_DROP) : FString());', 'return Then(Harms, Quiet(H));']] });
line('the arrival line has no gear', "the arrival line doesn't say what to put on", { [HURT]: [['? Gear(H) + TEXT(" on: ") + WhatHurts(H)', '? WhatHurts(H)']] });
line('a warning for a place without a landing', 'a place has another one', { [HURT]: [['return Found ? GOMG_HURTS[*Found] : Nothing;', 'return GOMG_HURTS[Found ? *Found : 0];']] });
line('the table slips by one', "a place has another one's warning", { [HURT]: [['return Found ? GOMG_HURTS[*Found] : Nothing;', 'return Found ? GOMG_HURTS[(*Found + 1) % UE_ARRAY_COUNT(GOMG_HURTS)] : Nothing;']] });
line('two creatures change places in the table', "the table's creatures aren't in the order its bits count", { [TABLE]: [['Desc_HogCliff.Desc_HogCliff_C"), TEXT("Cliff Hog")', 'Desc_HogAlpha.Desc_HogAlpha_C"), TEXT("Alpha Hog")']] });
PLANTS[PLANTS.length - 1].red = "a creature that's near isn't named";
line('names in English everywhere', 'gear and creatures are in English for a German player', { [PLACES]: [['const FString Name = OneLine(UFGItemDescriptor::GetItemName(Cls).ToString());', 'const FString Name = English;']] });
line("the Norwegian suit's line break stays in", 'a name that breaks the line, or none', { [PLACES]: [['const FString Name = OneLine(UFGItemDescriptor::GetItemName(Cls).ToString());', 'const FString Name = UFGItemDescriptor::GetItemName(Cls).ToString();']] });
line('a click says nothing on arrival', 'a click on a place in the gas says nothing on arrival', { [CLIENT]: [['const FString Hurts = GOMGHurts::Arrival(Hurt);', 'const FString Hurts;']] });
line("the map's line says nothing on arrival", 'the line the map copies says nothing on arrival', { [CLIENT]: [['if (Place != INDEX_NONE) { GoTo(Place, T.After); return true; }', '']] });
line("the map's line looks for its own floor", "a line off the map isn't the trip a click is", { [CLIENT]: [['if (Place != INDEX_NONE) { GoTo(Place, T.After); return true; }', 'if (Place != INDEX_NONE) { const FGOMGHurtDef H = GOMGHurts::Of(Place); Send(T.Target, nullptr, GOMGFlags::ExactFirst, PlaceLabel(Place), GOMGHurts::Arrival(H), H); return true; }']] });
line('an earlier trip says nothing on arrival', "a place you've been to says nothing on arrival", { [CLIENT]: [['FText::FromString(Spot.Name), GOMGHurts::Arrival(Hurt), ', 'FText::FromString(Spot.Name), FString(), ']] });
line('the arrival line stays white', "the arrival line in the gas doesn't say you're covered", { 'GOMGClient.cpp': [['const bool bHurts = (Hurt.What & GOMGHurts::Harm) != 0;', 'const bool bHurts = false;']] });
line('any spot within 100 m counts as the landing', "your own place warns of what isn't there", { [HURT]: [['double BestD = 150.0;', 'double BestD = 10000.0;']] });
line("1.3.0's facing: towards the place, however near", "on the spot itself you're turned round by chance", { [FACE]: [['if (bReturn || FVector::Dist2D(Target, Stand) < 30.0) return CameYaw;', 'if (bReturn) return CameYaw;']] });
line('you never face the place', "you don't face the place you went to", { [FACE]: [['FVector::Dist2D(Target, Stand) < 30.0', 'FVector::Dist2D(Target, Stand) < 30000.0']] });
line('away from the place', "you don't face the place you went to", { [FACE]: [['FMath::Atan2(Target.Y - Stand.Y, Target.X - Stand.X)', 'FMath::Atan2(Stand.Y - Target.Y, Stand.X - Target.X)']] });
line("the map's line keeps you looking away", "the map's line doesn't turn you to the place", { [FACE]: [['bFromList ? INDEX_NONE : GOMGHurts::PlaceAt(Target)', 'INDEX_NONE']] });
const LAND = 'GOMGLanding.h';
line("a look one way is enough: out of the rock you see fine", 'beside the landing is inside a rock', { [LAND]: [[' || !Clear(Checked + Eye, Feet + Eye)', '']] });
line('a look the other way is enough', "beside the landing is on the other side of a rock's face", { [LAND]: [['!Clear(Feet + Eye, Checked + Eye) || ', '']] });
line('no look at the room', "with a thing on the landing you aren't put a step beside it", { [LAND]: [[' || !Fits(Feet)) continue;', ') continue;'], ['for (const double R : { 100.0,', 'for (const double R : { 20.0, 100.0,']] });
line('only one step away', "with a big thing on it you aren't put past it", { [LAND]: [['{ 100.0, 200.0, 300.0, 400.0 }', '{ 100.0 }']] });
line('any floor will do', 'beside the landing is another level', { [LAND]: [['FMath::Abs(Feet.Z - Checked.Z) > MaxStep || ', '']] });
line('the top of a boulder is as good as the ground', "you're put on top of a boulder with the ground a step away", { [LAND]: [['bExactly = bHere && FMath::Abs(Feet.Z - Spot.Z) <= Same;', 'bExactly = bHere;']] });
line('your own floor over the spot: nothing', "on your own floor over the spot you aren't put on it", { [LAND]: [['if (bHere) { OutFeet = Feet; return true; }', 'if (false) { OutFeet = Feet; return true; }']] });
line('a machine on your own floor: nothing', "with a machine on your own floor over the spot you aren't put beside it", { [LAND]: [['return NextTo(Spot, Level, Floor, Fits, Clear, OutFeet);', 'return false;']] });
line('no moved landing is marked', 'none of the moved landings is marked, or far too many are', { [PLACES]: [['Index < Num() && GOMG_PLACES[Index].LandKind == 3; }', 'Index < Num() && GOMG_PLACES[Index].LandKind == 9; }']] });
line('a moved landing counts as none', "a moved landing isn't known by its own spot", { [PLACES]: [['GOMG_PLACES[Index].LandKind == 1 || GOMG_PLACES[Index].LandKind == 3; }', 'GOMG_PLACES[Index].LandKind == 1; }']] });
line('Return faces the spot', 'Return turns you round', { [FACE]: [['if (bReturn || ', 'if (']] });
// nothing hurts you while a trip holds you, nor for five seconds after, and then it's over (GOMGShield.h)
const SHIELD = 'GOMGShield.h', HURTS = 'GOMGHurts.cpp', GAME = 'GOMGClient.cpp';
line('held, and nobody covers you', 'held, and something can hurt you', { [SHIELD]: [['{ One(Who, Now).Until = Now + Renew; }', '{ One(Who, Now); }']] });
line('the cover never runs out', 'nobody ends the hold, and the cover never runs out', { [SHIELD]: [['{ One(Who, Now).Until = Now + Renew; }', '{ One(Who, Now).Until = Now + 1e9; }'], ['return Now < O.Until && O.Until - Now <= Renew;', 'return Now < O.Until;']] });
line('landed, and it stays on', "ten minutes later you're still covered", { [SHIELD]: [['O.Until = Now + (bFull ? After + Slack : Short);', 'O.Until = 1e12;'], ['return Now < O.Until && O.Until - Now <= Renew;', 'return Now < O.Until;']] });
line('landed, and the hold goes on', "after landing it isn't five seconds", { [SHIELD]: [['O.Until = Now + (bFull ? After + Slack : Short);', '']] });
line('a refused trip keeps it', 'a refused trip leaves you covered', { [SHIELD]: [['if (O.Who == Who && O.Until > Now) O.Until = Now; }', 'if (O.Who == Who && O.Until > Now) O.Until = Now + 1; }']] });
line('the end of one is the end of all', "one player's end ends another's", { [SHIELD]: [['if (O.Who == Who && O.Until > Now) O.Until = Now; }', 'if (O.Until > Now) O.Until = Now; }']] });
line('one covered, all covered', 'somebody else is covered too', { [SHIELD]: [['for (const FOne& O : List) if (O.Who == Who) return Now < O.Until', 'for (const FOne& O : List) return Now < O.Until']] });
line('shutting down keeps the list', 'the mod shuts down and you stay covered', { [SHIELD]: [['void Clear() { List.Reset(); }', 'void Clear() {}']] });
line("another world's clock", "a new world's clock starts and you're covered for an hour", { [SHIELD]: [['return Now < O.Until && O.Until - Now <= Renew;', 'return Now < O.Until;']] });
line('the full time with every trip', 'landing again within a minute gives the full time once more', { [SHIELD]: [['const bool bFull = Now - O.Full >= AgainIn || Now < O.Full;', 'const bool bFull = true;']] });
line('the minute starts over with every trip', "a minute after the last five seconds you don't get them again", { [SHIELD]: [['if (bFull) O.Full = Now;', 'O.Full = Now;']] });
line('a trip on the spot counts', 'a trip to where you stand covers you', { [SHIELD]: [['if (MovedBy < Moved) { O.Until = Now; return 0; }', '']] });
line('nobody ever leaves the list', 'the list keeps everybody who ever travelled', { [SHIELD]: [['List.RemoveAll(', '(void)(']] });
line('two looks are enough', "three looks the same aren't enough, or two are", { [LAND]: [['constexpr int32 Looks = 3;', 'constexpr int32 Looks = 2;']] });
line('a landing that moved counts on', 'a landing that moved or went is taken for a settled one', { [LAND]: [['Same > 0 && FVector::Dist(At, Feet) < 5.0 ? Same + 1 : 1;', 'Same + 1;']] });
line('it says so without the server saying so', "it says nothing can hurt you, and that isn't so", { [HURTS]: [['if (Seconds < 5.0 || !(', 'if (!(']] });
line('it says so everywhere', 'it says nothing can hurt you where nothing would', { [HURTS]: [['if (Seconds < 5.0 || !((H.What & (Harm | Combat)) || H.Near)) return FString();', 'if (Seconds < 5.0) return FString();']] });
line('creatures are no reason to say so', "the arrival line among creatures doesn't say you're covered", { [HURTS]: [['!((H.What & (Harm | Combat)) || H.Near)', '!(H.What & Harm)']] });
line('the line stays', 'after five seconds it still says nothing can hurt you', { [GAME]: [['if (GAfterCover.At <= 0 || Now < GAfterCover.At) return;', 'return;']] });
line('the line goes early', 'the line is over before the five seconds are', { [GAME]: [['GAfterCover.At = FPlatformTime::Seconds() + Safe;', 'GAfterCover.At = FPlatformTime::Seconds() + 1;']] });
line('the rest of it comes over a new message', 'the rest of an old arrival line lands on a new one', { [GAME]: [['if (LastStatus().ToString() == Was.Said) Toast(', 'Toast(']] });
// the combat zones
line('no combat zone', 'not the combat zones we were given', { [TABLE]: [['{ "202b72aa", 132, ', '{ "202b72aa", 4, ']] });
line("a combat zone at the neighbour's", 'a combat zone is somewhere else', { [TABLE]: [['{ "202b72aa", 132, ', '{ "202b72aa", 4, '], ['{ "49119d23", 0, ', '{ "49119d23", 128, ']] });
line('the night is left out', "the combat zone doesn't say when, or not at the end", { [HURT]: [['TEXT("Combat zone at night, enter at your own risk")', 'TEXT("Combat zone, enter at your own risk")']] });
line('only in the bar', "a combat zone isn't said once on the row and once in the bar", { [HURT]: [['return Under(O, Zone(H));', 'return O;']] });
line('twice in the bar', "a combat zone isn't said once on the row and once in the bar", { [HURT]: [['Fight.IsEmpty() ? Fight : Fight + TEXT("."));', 'Fight.IsEmpty() ? Fight : Fight + TEXT(". ") + Fight + TEXT("."));']] });
line('gas and a combat zone in one line', 'gas and a combat zone run into one line', { [HURT]: [['A + TEXT("\\n") + B; }', 'A + TEXT(" ") + B; }']] });
line('no word on arrival in a combat zone', "the arrival line in a combat zone doesn't say you're covered", { [HURT]: [['(H.What & (Harm | Combat)) || H.Near', '(H.What & Harm) || H.Near']] });
