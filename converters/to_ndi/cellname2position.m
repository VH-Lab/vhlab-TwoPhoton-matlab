function [x,y] = cellname2position(exppath, cellname, dirname)
% CELLNAME2POSITION - get a position of a cellname in a vhlab 2-photon experiment
%
% [X,Y] = CELLNAME2POSITION(EXPPATH, CELLNAME, [DIRNAME])
%
% Finds the position in pixels of the cell with the name CELLNAME (such as
% 'cell 99 ref t00002') in the experiment directory EXPPATH. The position is
% the center of the outline of the cell (the mean of its xi and yi points).
%
% All of the stack files in EXPPATH/analysis/scratch are searched.
%
% If DIRNAME is given, the position of the cell in the recording in the test
% directory DIRNAME is returned, which takes into account any changes to the
% cell's position that were made in analyzetpstack. Otherwise, the position
% where the cell was first drawn is returned.
%
% Example:
%     % if S is an ndi.session
%     e = S.getelements();
%     [x,y]=cellname2position(S.path,e{100}.name);
%
% See also: TPSTACKCELLINFO

if nargin<3, dirname = ''; end;

x = [];
y = [];

data = textscan(cellname, 'cell %f ref %s');
if isempty(data{1}) || isempty(data{2}),
	error(['Could not interpret cell name ''' cellname '''; expected ''cell N ref DIRNAME''.']);
end;
index = data{1}(1);
refdirname = data{2}{1};

d = dir(fullfile(exppath,'analysis','scratch','*.stack'));

for i=1:numel(d),
	stackfile = fullfile(exppath,'analysis','scratch',d(i).name);
	stack = load(stackfile,'-mat');
	I = find (strcmp({stack.celllist.dirname},refdirname) & [stack.celllist.index]==index);
	if ~isempty(I)
		if numel(I) ~= 1
			error(['Too many matches.']);
		end
		if isempty(dirname),
			x = mean(stack.celllist(I).xi);
			y = mean(stack.celllist(I).yi);
		else,
			cells = tpStackCellInfo(stackfile,exppath);
			r = find(strcmp({cells(I).recordings.dirname},dirname));
			if isempty(r),
				error(['Cell ' cellname ' has no recording in directory ' dirname '.']);
			end;
			x = cells(I).recordings(r(1)).x;
			y = cells(I).recordings(r(1)).y;
		end;
		return;
	end
end

if isempty(x)
	error(['Could not find position for cell ' cellname ' in experiment ' exppath '.']);
end
